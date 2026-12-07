# Production environment variables

variable "environment" {
  description = "Environment name"
  type        = string
  default     = "production"
}

variable "vpc_cidr" {
  description = "CIDR block for VPC"
  type        = string
  default     = "10.2.0.0/16"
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

locals {
  name_prefix = "goodloan-${var.environment}"
  dns_prefix  = var.environment == "production" ? "" : "${var.environment}-"
}
