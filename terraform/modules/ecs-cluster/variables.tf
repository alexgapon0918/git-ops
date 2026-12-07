# ECS Cluster module variables

variable "environment" {
  description = "Environment name (staging, production)"
  type        = string
}

variable "name_prefix" {
  description = "Prefix for resource names"
  type        = string
}

variable "vpc_id" {
  description = "VPC ID"
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR block"
  type        = string
}

variable "public_subnet_ids" {
  description = "List of public subnet IDs for ALB"
  type        = list(string)
}

variable "certificate_arn" {
  description = "ACM certificate ARN for HTTPS"
  type        = string
}

variable "dns_prefix" {
  description = "DNS prefix for Route53 records (e.g., 'staging-' or '')"
  type        = string
  default     = ""
}

variable "domain_name" {
  description = "Domain name for Route53 records"
  type        = string
}

variable "vpn_cidr" {
  description = "VPN client CIDR for developer access to internal services (e.g. Grafana, OpenSearch)"
  type        = string
  default     = ""
}
