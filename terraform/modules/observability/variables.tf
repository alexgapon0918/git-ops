# Observability module variables

variable "environment" {
  description = "Environment name (staging, production)"
  type        = string
}

variable "name_prefix" {
  description = "Prefix for resource names"
  type        = string
}

variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "vpc_id" {
  description = "VPC ID"
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR block"
  type        = string
}

variable "private_subnet_ids" {
  description = "List of private subnet IDs"
  type        = list(string)
}

variable "ecs_security_group_id" {
  description = "Security group ID for ECS tasks"
  type        = string
}

variable "alb_security_group_id" {
  description = "ALB security group ID for OTEL Collector browser access"
  type        = string
}

variable "otel_target_group_arn" {
  description = "ALB target group ARN for OTEL Collector HTTP endpoint (browser telemetry)"
  type        = string
}

variable "vpn_cidr" {
  description = "CIDR block for VPN clients"
  type        = string
  default     = "10.0.5.0/24"
}

variable "cluster_id" {
  description = "ECS cluster ID"
  type        = string
}

variable "execution_role_arn" {
  description = "ECS task execution role ARN"
  type        = string
}

variable "log_group_name" {
  description = "CloudWatch log group name"
  type        = string
}

variable "service_discovery_namespace_id" {
  description = "Service discovery namespace ID"
  type        = string
}

variable "service_discovery_hosted_zone_id" {
  description = "Service discovery private hosted zone ID for DNS records"
  type        = string
}

variable "enable_grafana" {
  description = "Enable AWS Managed Grafana (requires AWS SSO or SAML IdP)"
  type        = bool
  default     = false
}
