# Staging environment variables

variable "environment" {
  description = "Environment name"
  type        = string
  default     = "staging"
}

variable "aws_region" {
  description = "AWS region for resources"
  type        = string
  default     = "us-east-1"
}

variable "vpc_cidr" {
  description = "CIDR block for VPC"
  type        = string
  default     = "10.1.0.0/16"
}

variable "domain_name" {
  description = "Primary domain name"
  type        = string
  default     = "gdln-app.com"
}

# Feature flags for optional components
variable "enable_bastion" {
  description = "Enable bastion host with VPN"
  type        = bool
  default     = true
}

variable "enable_observability" {
  description = "Enable observability stack (OpenSearch, Prometheus, Grafana)"
  type        = bool
  default     = true
}

# Database override for temp prod copy (EXSTNGIMPL-67 onboarding staging validation)
variable "db_host_override" {
  description = "Override DB_HOST for backend (e.g., temp prod copy endpoint). Empty = use module.database.sales_address"
  type        = string
  default     = ""
}

variable "db_name_override" {
  description = "Override DB_NAME for backend (e.g., 'goodloan' for prod copy). Empty = use 'sales'"
  type        = string
  default     = ""
}

locals {
  name_prefix = "goodloan-${var.environment}"
  dns_prefix  = var.environment == "production" ? "" : "${var.environment}-"
}
