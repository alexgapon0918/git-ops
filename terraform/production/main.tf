# Production environment main configuration
# Calls shared modules with production-specific parameters

# Load image versions from versions.json
locals {
  versions = jsondecode(file("${path.module}/versions.json"))
}

# Data source for Route53 hosted zone
data "aws_route53_zone" "main" {
  name         = var.domain_name
  private_zone = false
}

# Data source for ACM certificate
# Use root domain (goodloan.net) as that's the primary domain on the wildcard cert
# Include PENDING_VALIDATION to allow planning before domain registration
data "aws_acm_certificate" "main" {
  domain      = var.domain_name
  statuses    = ["ISSUED", "PENDING_VALIDATION"]
  most_recent = true
}

# Networking module - creates VPC, subnets, NAT gateways
module "networking" {
  source = "../modules/networking"

  environment = var.environment
  name_prefix = local.name_prefix
  vpc_cidr    = var.vpc_cidr

  # Create 3 AZs for production (high availability)
  availability_zones = ["us-east-1a", "us-east-1b", "us-east-1c"]
}

# ECS Cluster
module "ecs_cluster" {
  source = "../modules/ecs-cluster"

  environment       = var.environment
  name_prefix       = local.name_prefix
  domain_name       = var.domain_name
  vpc_id            = module.networking.vpc_id
  vpc_cidr          = module.networking.vpc_cidr_block
  public_subnet_ids = module.networking.public_subnet_ids
  certificate_arn   = data.aws_acm_certificate.main.arn
}

# Bastion host with L2TP/IPSec VPN
module "bastion" {
  source = "../modules/bastion"
  count  = var.enable_bastion ? 1 : 0

  environment    = var.environment
  name_prefix    = local.name_prefix
  vpc_id         = module.networking.vpc_id
  vpc_cidr       = module.networking.vpc_cidr_block
  public_subnets = module.networking.public_subnet_ids
  dns_zone_id    = data.aws_route53_zone.main.zone_id
  dns_prefix     = local.dns_prefix
  domain_name    = var.domain_name
}

# Database module - creates NEW RDS instances (not touching existing)
module "database" {
  source = "../modules/database"

  environment           = var.environment
  name_prefix           = local.name_prefix
  vpc_id                = module.networking.vpc_id
  private_subnet_ids    = module.networking.private_subnet_ids
  ecs_security_group_id = module.ecs_cluster.ecs_tasks_security_group_id
  vpn_cidr              = "10.0.5.0/24" # L2TP VPN DHCP range
}

# Backend ECS service
module "backend" {
  source = "../modules/ecs-service"

  environment    = var.environment
  name_prefix    = local.name_prefix
  service_name   = "backend"
  image_tag      = local.versions.backend
  container_port = 8000
  cpu            = 1024
  memory         = 2048
  desired_count  = 2 # Production runs 2+ instances for HA

  cluster_id         = module.ecs_cluster.cluster_id
  cluster_name       = module.ecs_cluster.cluster_name
  vpc_id             = module.networking.vpc_id
  private_subnet_ids = module.networking.private_subnet_ids
  security_group_id  = module.ecs_cluster.ecs_tasks_security_group_id
  execution_role_arn = module.ecs_cluster.ecs_task_execution_role_arn
  task_role_arn      = module.ecs_cluster.ecs_task_role_arn
  log_group_name     = module.ecs_cluster.log_group_name

  # ALB configuration
  alb_listener_arn      = module.ecs_cluster.https_listener_arn
  alb_security_group_id = module.ecs_cluster.alb_security_group_id
  health_check_path     = "/health/"
  host_headers          = ["api-v2.${var.domain_name}"]

  # Auto scaling for production
  enable_autoscaling = true
  min_capacity       = 2
  max_capacity       = 6

  # Service discovery
  service_discovery_namespace_id = module.ecs_cluster.service_discovery_namespace_id
}

# Calculations ECS service (migrated from Lambda)
module "calculations" {
  source = "../modules/ecs-service"

  environment    = var.environment
  name_prefix    = local.name_prefix
  service_name   = "calculations"
  image_tag      = local.versions.calculations
  container_port = 8080
  cpu            = 512
  memory         = 1024
  desired_count  = 2 # Production runs 2+ instances for HA

  cluster_id         = module.ecs_cluster.cluster_id
  cluster_name       = module.ecs_cluster.cluster_name
  vpc_id             = module.networking.vpc_id
  private_subnet_ids = module.networking.private_subnet_ids
  security_group_id  = module.ecs_cluster.ecs_tasks_security_group_id
  execution_role_arn = module.ecs_cluster.ecs_task_execution_role_arn
  task_role_arn      = module.ecs_cluster.ecs_task_role_arn
  log_group_name     = module.ecs_cluster.log_group_name

  # Internal service - no ALB
  internal_only = true

  # Auto scaling for production
  enable_autoscaling = true
  min_capacity       = 2
  max_capacity       = 4

  # Service discovery for internal access
  service_discovery_namespace_id = module.ecs_cluster.service_discovery_namespace_id
}

# Frontend CDN - S3 + CloudFront for Angular app
module "frontend_cdn" {
  source = "../modules/frontend-cdn"

  environment     = var.environment
  name_prefix     = local.name_prefix
  domain_name     = var.domain_name
  dns_prefix      = local.dns_prefix
  certificate_arn = data.aws_acm_certificate.main.arn
  route53_zone_id = data.aws_route53_zone.main.zone_id
}
