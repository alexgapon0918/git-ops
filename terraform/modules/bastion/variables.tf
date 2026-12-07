# Bastion module variables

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

variable "public_subnets" {
  description = "List of public subnet IDs"
  type        = list(string)
}

variable "dns_zone_id" {
  description = "Route53 zone ID"
  type        = string
}

variable "dns_prefix" {
  description = "DNS prefix (e.g., 'staging-' or '')"
  type        = string
}

variable "domain_name" {
  description = "Domain name"
  type        = string
}

variable "ssh_allowed_cidrs" {
  description = "CIDR blocks allowed for SSH access"
  type        = list(string)
  default     = ["0.0.0.0/0"] # Should be restricted in production
}

variable "vpc_cidr" {
  description = "VPC CIDR block for VPN routing"
  type        = string
}

variable "private_route_table_ids" {
  description = "Private subnet route table IDs for VPN client routing"
  type        = list(string)
  default     = []
}
