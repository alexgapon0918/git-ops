# Database module variables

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

variable "private_subnet_ids" {
  description = "List of private subnet IDs"
  type        = list(string)
}

variable "ecs_security_group_id" {
  description = "ECS tasks security group ID for DB access"
  type        = string
}

variable "vpn_cidr" {
  description = "VPN CIDR for developer access"
  type        = string
  default     = "10.0.5.0/24"
}
