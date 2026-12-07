# Staging environment main configuration
# Calls shared modules with staging-specific parameters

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

  # Create 2 AZs for staging (cost optimization)
  availability_zones = ["us-east-1a", "us-east-1b"]
}

# ECS Cluster
module "ecs_cluster" {
  source = "../modules/ecs-cluster"

  environment       = var.environment
  name_prefix       = local.name_prefix
  vpc_id            = module.networking.vpc_id
  vpc_cidr          = module.networking.vpc_cidr_block
  public_subnet_ids = module.networking.public_subnet_ids
  certificate_arn   = data.aws_acm_certificate.main.arn
  dns_prefix        = local.dns_prefix
  domain_name       = var.domain_name
  vpn_cidr          = "10.0.5.0/24"
}

# Bastion host with L2TP/IPSec VPN
module "bastion" {
  source = "../modules/bastion"
  count  = var.enable_bastion ? 1 : 0

  environment             = var.environment
  name_prefix             = local.name_prefix
  vpc_id                  = module.networking.vpc_id
  vpc_cidr                = module.networking.vpc_cidr_block
  public_subnets          = module.networking.public_subnet_ids
  private_route_table_ids = module.networking.private_route_table_ids
  dns_zone_id             = data.aws_route53_zone.main.zone_id
  dns_prefix              = local.dns_prefix
  domain_name             = var.domain_name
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

# Django secret key for backend service
resource "random_password" "django_secret_key" {
  length  = 50
  special = true
}

resource "aws_secretsmanager_secret" "django_secret_key" {
  name                    = "${var.environment}/django-secret-key"
  recovery_window_in_days = 0

  tags = {
    Name        = "${local.name_prefix}-django-secret-key"
    Environment = var.environment
  }
}

resource "aws_secretsmanager_secret_version" "django_secret_key" {
  secret_id     = aws_secretsmanager_secret.django_secret_key.id
  secret_string = random_password.django_secret_key.result
}

# Backend ECS service
module "backend" {
  source = "../modules/ecs-service"

  environment    = var.environment
  name_prefix    = local.name_prefix
  service_name   = "backend"
  image_tag      = local.versions.backend
  container_port = 8000
  cpu            = 512
  memory         = 1024
  desired_count  = 1 # Staging uses 1 instance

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
  host_headers          = ["${local.dns_prefix}api-v2.${var.domain_name}"]

  # Service discovery
  service_discovery_namespace_id = module.ecs_cluster.service_discovery_namespace_id

  # Environment variables for database connection
  # db_host_override / db_name_override: used to temporarily point at prod DB copy for staging validation (EXSTNGIMPL-67)
  environment_variables = [
    # Sales database (primary) — overridable for staging validation
    { name = "DB_HOST", value = var.db_host_override != "" ? var.db_host_override : module.database.sales_address },
    { name = "DB_NAME", value = var.db_name_override != "" ? var.db_name_override : "sales" },
    { name = "DB_USER", value = module.database.db_username },
    { name = "DB_PORT", value = "5432" },
    # Auth database (NOT overridden — stays on staging auth RDS)
    { name = "DB_HOST_FOR_AUTH", value = module.database.auth_address },
    { name = "DB_NAME_FOR_AUTH", value = "auth" },
    { name = "DB_USER_FOR_AUTH", value = module.database.db_username },
    { name = "DB_PORT_FOR_AUTH", value = "5432" },
    # Django settings
    { name = "DEBUG", value = "False" },
    # ELT migration toggle — set to "true" to use PostgreSQL calculations instead of Python (EXSTNGIMPL-165)
    { name = "USE_ELT_CALCULATIONS", value = "true" },
    { name = "ALLOWED_HOSTS", value = "${local.dns_prefix}api-v2.${var.domain_name}" },
    { name = "CSRF_TRUSTED_ORIGINS", value = "https://${local.dns_prefix}api-v2.${var.domain_name}" },
    # OpenTelemetry configuration
    { name = "OTEL_SERVICE_NAME", value = "backend" },
    { name = "OTEL_EXPORTER_OTLP_ENDPOINT", value = "http://otel-collector.staging.local:4317" },
    { name = "OTEL_EXPORTER_OTLP_PROTOCOL", value = "grpc" },
    { name = "OTEL_RESOURCE_ATTRIBUTES", value = "service.namespace=goodloan,service.version=1.0.0,deployment.environment=${var.environment}" },
    # SNS topic ARNs for notifications
    { name = "SNS_DOWNLOAD_REQUEST_TOPIC_ARN", value = aws_sns_topic.download_request_notification.arn },
    { name = "SNS_SIGNUP_TOPIC_ARN", value = aws_sns_topic.signup_notification.arn },
    { name = "SNS_WEBSITE_TOPIC_ARN", value = aws_sns_topic.website_notification.arn },
    # S3 document storage — boto3 uses ECS task role credentials automatically
    { name = "AWS_STORAGE_BUCKET_NAME", value = module.document_storage.bucket_name },
  ]

  # Secrets from Secrets Manager
  secrets = [
    {
      name      = "DJANGO_SECRET_KEY"
      valueFrom = aws_secretsmanager_secret.django_secret_key.arn
    },
    {
      name      = "DB_PASSWORD"
      valueFrom = module.database.db_password_secret_arn
    },
    {
      name      = "DB_PASSWORD_FOR_AUTH"
      valueFrom = module.database.db_password_secret_arn
    }
  ]
}

# Calculations ECS service (migrated from Lambda)
module "calculations" {
  source = "../modules/ecs-service"

  environment    = var.environment
  name_prefix    = local.name_prefix
  service_name   = "calculations"
  image_tag      = local.versions.calculations
  container_port = 8080
  cpu            = 256
  memory         = 512
  desired_count  = 1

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

  # Service discovery for internal access
  service_discovery_namespace_id = module.ecs_cluster.service_discovery_namespace_id

  # OpenTelemetry tracing
  enable_otel             = true
  otel_collector_endpoint = "otel-collector.staging.local"

  # Database connection (same RDS as backend, sales DB only)
  environment_variables = [
    { name = "DB_HOST", value = module.database.sales_address },
    { name = "DB_NAME", value = "sales" },
    { name = "DB_USER", value = module.database.db_username },
    { name = "DB_PORT", value = "5432" },
    # Tracers API config (non-sensitive)
    { name = "TRACERS_API_URL", value = "https://devapi.endato.com/Contact/Enrich" },
    { name = "TRACERS_SEARCH_TYPE", value = "DevAPIContactEnrich" },
    # Tracers API credentials (from SOPS-encrypted file)
    { name = "TRACERS_API_NAME", value = local.sops_secrets["tracers_api_name"] },
    { name = "TRACERS_API_PASSWORD", value = local.sops_secrets["tracers_api_password"] },
  ]

  secrets = [
    {
      name      = "DB_PASSWORD"
      valueFrom = module.database.db_password_secret_arn
    },
  ]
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

# Route53 record for API endpoint (ALB)
resource "aws_route53_record" "api" {
  zone_id = data.aws_route53_zone.main.zone_id
  name    = "${local.dns_prefix}api-v2.${var.domain_name}"
  type    = "A"

  alias {
    name                   = module.ecs_cluster.alb_dns_name
    zone_id                = module.ecs_cluster.alb_zone_id
    evaluate_target_health = true
  }
}

# Observability - OpenSearch, Prometheus, Grafana, OTEL Collector
module "observability" {
  source = "../modules/observability"
  count  = var.enable_observability ? 1 : 0

  environment                      = var.environment
  name_prefix                      = local.name_prefix
  vpc_id                           = module.networking.vpc_id
  vpc_cidr                         = module.networking.vpc_cidr_block
  private_subnet_ids               = module.networking.private_subnet_ids
  ecs_security_group_id            = module.ecs_cluster.ecs_tasks_security_group_id
  alb_security_group_id            = module.ecs_cluster.alb_security_group_id
  otel_target_group_arn            = module.ecs_cluster.otel_target_group_arn
  vpn_cidr                         = "10.0.5.0/24"
  cluster_id                       = module.ecs_cluster.cluster_id
  execution_role_arn               = module.ecs_cluster.ecs_task_execution_role_arn
  log_group_name                   = module.ecs_cluster.log_group_name
  service_discovery_namespace_id   = module.ecs_cluster.service_discovery_namespace_id
  service_discovery_hosted_zone_id = module.ecs_cluster.service_discovery_hosted_zone_id
}

# Grafana admin password
resource "random_password" "grafana_admin" {
  length  = 24
  special = false
}

resource "aws_secretsmanager_secret" "grafana_admin" {
  name                    = "${var.environment}/grafana-admin"
  recovery_window_in_days = 0

  tags = {
    Name        = "${local.name_prefix}-grafana-admin"
    Environment = var.environment
  }
}

resource "aws_secretsmanager_secret_version" "grafana_admin" {
  secret_id     = aws_secretsmanager_secret.grafana_admin.id
  secret_string = random_password.grafana_admin.result
}

# AMP read permissions for ECS task role (used by Grafana)
resource "aws_iam_role_policy" "ecs_task_amp_read" {
  count = var.enable_observability ? 1 : 0
  name  = "${local.name_prefix}-ecs-task-amp-read"
  role  = module.ecs_cluster.ecs_task_role_name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "aps:QueryMetrics",
          "aps:GetLabels",
          "aps:GetSeries",
          "aps:GetMetricMetadata",
          "aps:ListWorkspaces",
          "aps:DescribeWorkspace"
        ]
        Resource = "*"
      }
    ]
  })
}

# Grafana ECS service (VPN-only, accessed via service discovery)
module "grafana" {
  source = "../modules/ecs-service"
  count  = var.enable_observability ? 1 : 0

  environment       = var.environment
  name_prefix       = local.name_prefix
  service_name      = "grafana"
  image_uri         = "grafana/grafana:11.4.0"
  image_tag         = "11.4.0"
  container_port    = 3000
  cpu               = 256
  memory            = 512
  desired_count     = 1
  internal_only     = true
  health_check_path = "/api/health"

  cluster_id         = module.ecs_cluster.cluster_id
  cluster_name       = module.ecs_cluster.cluster_name
  vpc_id             = module.networking.vpc_id
  private_subnet_ids = module.networking.private_subnet_ids
  security_group_id  = module.ecs_cluster.ecs_tasks_security_group_id
  execution_role_arn = module.ecs_cluster.ecs_task_execution_role_arn
  task_role_arn      = module.ecs_cluster.ecs_task_role_arn
  log_group_name     = module.ecs_cluster.log_group_name

  # Service discovery
  service_discovery_namespace_id = module.ecs_cluster.service_discovery_namespace_id

  # Override ENTRYPOINT (/run.sh) to write provisioning config first
  entry_point = ["sh", "-c"]
  command = [
    "printf '%s' \"$${GF_PROVISIONING_DATASOURCES}\" > /etc/grafana/provisioning/datasources/datasources.yaml && mkdir -p /var/lib/grafana/dashboards && printf '%s' \"$${GF_PROVISIONING_DASHBOARDS}\" > /etc/grafana/provisioning/dashboards/dashboards.yaml && printf '%s' \"$${GF_DASHBOARD_BACKEND}\" > /var/lib/grafana/dashboards/backend.json && printf '%s' \"$${GF_PROVISIONING_ALERTING}\" > /etc/grafana/provisioning/alerting/alerts.yaml && exec /run.sh"
  ]

  environment_variables = [
    { name = "GF_SECURITY_ADMIN_USER", value = "admin" },
    { name = "GF_SERVER_ROOT_URL", value = "http://grafana.${var.environment}.local:3000" },
    # Anonymous auth — VPN-only access, no login required
    { name = "GF_AUTH_ANONYMOUS_ENABLED", value = "true" },
    { name = "GF_AUTH_ANONYMOUS_ORG_ROLE", value = "Admin" },
    # SigV4 for Prometheus data source
    { name = "GF_AUTH_SIGV4_AUTH_ENABLED", value = "true" },
    { name = "AWS_DEFAULT_REGION", value = var.aws_region },
    # Provisioned data source config (written to disk via command)
    {
      name = "GF_PROVISIONING_DATASOURCES"
      value = yamlencode({
        apiVersion = 1
        datasources = [
          {
            name      = "Amazon Managed Prometheus"
            uid       = "prometheus"
            type      = "prometheus"
            access    = "proxy"
            url       = module.observability[0].prometheus_endpoint
            isDefault = true
            jsonData = {
              sigV4Auth     = true
              sigV4AuthType = "default"
              sigV4Region   = var.aws_region
            }
          }
        ]
      })
    },
    {
      name = "GF_PROVISIONING_DASHBOARDS"
      value = yamlencode({
        apiVersion = 1
        providers = [
          {
            name = "default"
            type = "file"
            options = {
              path = "/var/lib/grafana/dashboards"
            }
          }
        ]
      })
    },
    {
      name  = "GF_DASHBOARD_BACKEND"
      value = file("${path.module}/../modules/observability/grafana-dashboard.json")
    },
    {
      name = "GF_PROVISIONING_ALERTING"
      value = yamlencode({
        apiVersion = 1
        groups = [
          {
            orgId    = 1
            name     = "backend_alerts"
            folder   = "Backend"
            interval = "1m"
            rules = [
              {
                uid       = "high_error_rate"
                title     = "High Error Rate"
                condition = "C"
                data = [
                  {
                    refId             = "A"
                    relativeTimeRange = { from = 300, to = 0 }
                    datasourceUid     = "prometheus"
                    model = {
                      expr  = "sum(rate(http_server_duration_milliseconds_count{http_status_code=~\"5..\"}[5m])) / sum(rate(http_server_duration_milliseconds_count[5m]))"
                      refId = "A"
                    }
                  },
                  {
                    refId         = "B"
                    datasourceUid = "__expr__"
                    model = {
                      type    = "reduce"
                      reducer = "last"
                      refId   = "B"
                    }
                  },
                  {
                    refId         = "C"
                    datasourceUid = "__expr__"
                    model = {
                      type = "threshold"
                      conditions = [
                        {
                          evaluator = {
                            params = [0.05]
                            type   = "gt"
                          }
                        }
                      ]
                      refId = "C"
                    }
                  }
                ]
                for         = "5m"
                annotations = { summary = "Error rate above 5%" }
                labels      = { severity = "warning" }
              },
              {
                uid       = "high_latency"
                title     = "High Latency (p99)"
                condition = "C"
                data = [
                  {
                    refId             = "A"
                    relativeTimeRange = { from = 300, to = 0 }
                    datasourceUid     = "prometheus"
                    model = {
                      expr  = "histogram_quantile(0.99, sum(rate(http_server_duration_milliseconds_bucket[5m])) by (le))"
                      refId = "A"
                    }
                  },
                  {
                    refId         = "B"
                    datasourceUid = "__expr__"
                    model = {
                      type    = "reduce"
                      reducer = "last"
                      refId   = "B"
                    }
                  },
                  {
                    refId         = "C"
                    datasourceUid = "__expr__"
                    model = {
                      type = "threshold"
                      conditions = [
                        {
                          evaluator = {
                            params = [2000]
                            type   = "gt"
                          }
                        }
                      ]
                      refId = "C"
                    }
                  }
                ]
                for         = "5m"
                annotations = { summary = "p99 latency above 2000ms" }
                labels      = { severity = "warning" }
              },
              {
                uid         = "no_traffic"
                title       = "No Traffic"
                condition   = "C"
                noDataState = "Alerting"
                data = [
                  {
                    refId             = "A"
                    relativeTimeRange = { from = 600, to = 0 }
                    datasourceUid     = "prometheus"
                    model = {
                      expr  = "sum(rate(http_server_duration_milliseconds_count[5m]))"
                      refId = "A"
                    }
                  },
                  {
                    refId         = "B"
                    datasourceUid = "__expr__"
                    model = {
                      type    = "reduce"
                      reducer = "last"
                      refId   = "B"
                    }
                  },
                  {
                    refId         = "C"
                    datasourceUid = "__expr__"
                    model = {
                      type = "threshold"
                      conditions = [
                        {
                          evaluator = {
                            params = [0.001]
                            type   = "lt"
                          }
                        }
                      ]
                      refId = "C"
                    }
                  }
                ]
                for         = "10m"
                annotations = { summary = "No HTTP traffic for 10 minutes" }
                labels      = { severity = "critical" }
              }
            ]
          }
        ]
      })
    },
  ]

  secrets = [
    {
      name      = "GF_SECURITY_ADMIN_PASSWORD"
      valueFrom = aws_secretsmanager_secret.grafana_admin.arn
    }
  ]
}

# ─── Cognito User Pool (staging — fresh pool, mirrors prod config, empty) ─────
# This is a NEW pool for staging. Old prod pool (us-east-1_F8iUwAyyl) is untouched.
# Frontend staging build should use the outputs below for COGNITO_USER_POOL_ID
# and COGNITO_CLIENT_ID.

resource "aws_cognito_user_pool" "main" {
  name = "${local.name_prefix}-client-acquisition"

  mfa_configuration        = "OFF"
  auto_verified_attributes = ["email"]
  username_attributes      = ["email"]

  password_policy {
    minimum_length                   = 8
    require_uppercase                = true
    require_lowercase                = true
    require_numbers                  = true
    require_symbols                  = true
    temporary_password_validity_days = 7
  }

  account_recovery_setting {
    recovery_mechanism {
      name     = "verified_email"
      priority = 1
    }
    recovery_mechanism {
      name     = "verified_phone_number"
      priority = 2
    }
  }

  email_configuration {
    email_sending_account = "COGNITO_DEFAULT"
  }

  tags = {
    Name        = "${local.name_prefix}-client-acquisition"
    Environment = var.environment
  }
}

resource "aws_cognito_user_pool_client" "frontend" {
  name         = "${local.name_prefix}-client-acquisition"
  user_pool_id = aws_cognito_user_pool.main.id

  explicit_auth_flows = [
    "ALLOW_REFRESH_TOKEN_AUTH",
    "ALLOW_USER_AUTH",
    "ALLOW_USER_SRP_AUTH",
  ]

  prevent_user_existence_errors = "ENABLED"
  enable_token_revocation       = true

  access_token_validity  = 60
  id_token_validity      = 60
  refresh_token_validity = 5

  token_validity_units {
    access_token  = "minutes"
    id_token      = "minutes"
    refresh_token = "days"
  }
}

output "cognito_user_pool_id" {
  description = "Staging Cognito user pool ID (for frontend COGNITO_USER_POOL_ID)"
  value       = aws_cognito_user_pool.main.id
}

output "cognito_user_pool_client_id" {
  description = "Staging Cognito app client ID (for frontend COGNITO_CLIENT_ID)"
  value       = aws_cognito_user_pool_client.frontend.id
}

# ─── Temp Cognito Pool for Onboarding Test (USERNAME-based, mirrors prod) ─────
# This pool uses USERNAME login (not email) to match production pool behavior.
# Used for EXSTNGIMPL-67 onboarding staging validation.
# Delete after production onboarding is complete.

resource "aws_cognito_user_pool" "onboarding_test" {
  name = "${local.name_prefix}-onboarding-test"

  mfa_configuration = "OFF"

  # USERNAME-based login (same as prod pool us-east-1_7JwAWAR0n)
  # NO username_attributes = prod uses plain usernames like "johndoe"

  password_policy {
    minimum_length                   = 8
    require_uppercase                = false
    require_lowercase                = false
    require_numbers                  = false
    require_symbols                  = false
    temporary_password_validity_days = 7
  }

  schema {
    name                = "email"
    attribute_data_type = "String"
    mutable             = true
    required            = false
  }

  schema {
    name                = "name"
    attribute_data_type = "String"
    mutable             = true
    required            = false
  }

  schema {
    name                = "given_name"
    attribute_data_type = "String"
    mutable             = true
    required            = false
  }

  schema {
    name                = "family_name"
    attribute_data_type = "String"
    mutable             = true
    required            = false
  }

  tags = {
    Name        = "${local.name_prefix}-onboarding-test"
    Environment = var.environment
    Purpose     = "EXSTNGIMPL-67 staging validation"
    Temporary   = "true"
  }

  # AWS Cognito does not allow modifying or removing schema attributes on an
  # existing user pool. The deployed pool's schema has drifted from this config,
  # so every `terraform apply` aborts with "cannot modify or remove schema items",
  # which blocks ALL staging deploys (this is a full-environment apply). Ignore
  # schema drift here; changing the attribute set requires recreating the pool.
  lifecycle {
    ignore_changes = [schema]
  }
}

resource "aws_cognito_user_pool_client" "onboarding_test" {
  name         = "${local.name_prefix}-onboarding-test"
  user_pool_id = aws_cognito_user_pool.onboarding_test.id

  explicit_auth_flows = [
    "ALLOW_REFRESH_TOKEN_AUTH",
    "ALLOW_USER_SRP_AUTH",
  ]

  prevent_user_existence_errors = "ENABLED"
}

output "onboarding_cognito_pool_id" {
  description = "Temp onboarding test Cognito pool ID (USERNAME-based, mirrors prod)"
  value       = aws_cognito_user_pool.onboarding_test.id
}

output "onboarding_cognito_client_id" {
  description = "Temp onboarding test Cognito client ID"
  value       = aws_cognito_user_pool_client.onboarding_test.id
}

# ─── SNS Topics (staging) ─────────────────────────────────────────────────────
# Environment-prefixed so they never collide with the old prod topics (no prefix).

resource "aws_sns_topic" "download_request_notification" {
  name = "${local.name_prefix}-download-request"

  tags = {
    Name        = "${local.name_prefix}-download-request"
    Environment = var.environment
  }
}

resource "aws_sns_topic" "signup_notification" {
  name = "${local.name_prefix}-signup"

  tags = {
    Name        = "${local.name_prefix}-signup"
    Environment = var.environment
  }
}

resource "aws_sns_topic" "website_notification" {
  name = "${local.name_prefix}-website"

  tags = {
    Name        = "${local.name_prefix}-website"
    Environment = var.environment
  }
}

resource "aws_sns_topic" "dashboard_access_notification" {
  name = "${local.name_prefix}-dashboard-access"

  tags = {
    Name        = "${local.name_prefix}-dashboard-access"
    Environment = var.environment
  }
}

# ─── Document Storage S3 Bucket (staging) ────────────────────────────────────
# Fresh bucket for ECS-based backend. Old prod bucket is NOT imported.
# Backend accesses it via ECS task role — no explicit AWS keys needed.

module "document_storage" {
  source      = "../modules/document-storage"
  name_prefix = local.name_prefix
  environment = var.environment
}

# Allow ECS task role to read/write the document storage bucket
resource "aws_iam_role_policy" "ecs_task_s3_documents" {
  name = "${local.name_prefix}-ecs-task-s3-documents"
  role = module.ecs_cluster.ecs_task_role_name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject",
          "s3:ListBucket",
        ]
        Resource = [
          module.document_storage.bucket_arn,
          "${module.document_storage.bucket_arn}/*",
        ]
      }
    ]
  })
}

# Allow ECS task role to publish to staging SNS topics
resource "aws_iam_role_policy" "ecs_task_sns_publish" {
  name = "${local.name_prefix}-ecs-task-sns-publish"
  role = module.ecs_cluster.ecs_task_role_name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = ["sns:Publish"]
        Resource = [
          aws_sns_topic.download_request_notification.arn,
          aws_sns_topic.signup_notification.arn,
          aws_sns_topic.website_notification.arn,
          aws_sns_topic.dashboard_access_notification.arn,
        ]
      }
    ]
  })
}

# ─── Lambda functions (staging) ───────────────────────────────────────────────
# first-orion-precallsales + url-mapping + HTTP API Gateway v2 (fo-call-auth).
# Code is deployed by goodloan-ai/lambdas CI/CD via zip update —
# Terraform only manages the function shell and supporting infrastructure.

module "lambdas" {
  source      = "../modules/lambda"
  name_prefix = local.name_prefix
  environment = var.environment

  # OTEL observability via ADOT Lambda layer
  enable_otel                      = var.enable_observability
  vpc_id                           = module.networking.vpc_id
  private_subnet_ids               = module.networking.private_subnet_ids
  otel_collector_security_group_id = var.enable_observability ? module.observability[0].otel_collector_security_group_id : ""
}

output "first_orion_function_name" {
  description = "First Orion Lambda function name"
  value       = module.lambdas.first_orion_function_name
}

output "url_mapping_function_name" {
  description = "URL Mapping Lambda function name"
  value       = module.lambdas.url_mapping_function_name
}

output "fo_call_auth_endpoint" {
  description = "HTTP API endpoint for First Orion pre-call Lambda"
  value       = module.lambdas.fo_call_auth_endpoint
}

# Route53 record for OTEL Collector endpoint (browser telemetry)
resource "aws_route53_record" "otel" {
  count   = var.enable_observability ? 1 : 0
  zone_id = data.aws_route53_zone.main.zone_id
  name    = "${local.dns_prefix}otel.${var.domain_name}"
  type    = "A"

  alias {
    name                   = module.ecs_cluster.alb_dns_name
    zone_id                = module.ecs_cluster.alb_zone_id
    evaluate_target_health = true
  }
}
