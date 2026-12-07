# ECS Service module variables

variable "environment" {
  description = "Environment name (staging, production)"
  type        = string
}

variable "name_prefix" {
  description = "Prefix for resource names"
  type        = string
}

variable "service_name" {
  description = "Name of the service"
  type        = string
}

variable "image_tag" {
  description = "Docker image tag"
  type        = string
}

variable "container_port" {
  description = "Container port"
  type        = number
}

variable "cpu" {
  description = "CPU units for the task"
  type        = number
  default     = 256
}

variable "memory" {
  description = "Memory in MB for the task"
  type        = number
  default     = 512
}

variable "desired_count" {
  description = "Desired number of tasks"
  type        = number
  default     = 1
}

variable "cluster_id" {
  description = "ECS cluster ID"
  type        = string
}

variable "cluster_name" {
  description = "ECS cluster name"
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

variable "security_group_id" {
  description = "Security group ID for ECS tasks"
  type        = string
}

variable "execution_role_arn" {
  description = "ECS task execution role ARN"
  type        = string
}

variable "task_role_arn" {
  description = "ECS task role ARN"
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

variable "health_check_path" {
  description = "Health check path"
  type        = string
  default     = "/health"
}

variable "internal_only" {
  description = "If true, service is internal-only (no ALB)"
  type        = bool
  default     = false
}

variable "alb_listener_arn" {
  description = "ALB HTTPS listener ARN (required if not internal_only)"
  type        = string
  default     = ""
}

variable "alb_security_group_id" {
  description = "ALB security group ID"
  type        = string
  default     = ""
}

variable "listener_priority" {
  description = "ALB listener rule priority"
  type        = number
  default     = 100
}

variable "host_headers" {
  description = "Host headers for ALB routing"
  type        = list(string)
  default     = []
}

variable "environment_variables" {
  description = "Environment variables for the container"
  type = list(object({
    name  = string
    value = string
  }))
  default = []
}

variable "secrets" {
  description = "Secrets for the container"
  type = list(object({
    name      = string
    valueFrom = string
  }))
  default = []
}

variable "enable_autoscaling" {
  description = "Enable auto scaling"
  type        = bool
  default     = false
}

variable "min_capacity" {
  description = "Minimum number of tasks"
  type        = number
  default     = 1
}

variable "max_capacity" {
  description = "Maximum number of tasks"
  type        = number
  default     = 4
}

variable "image_uri" {
  description = "Full Docker image URI (overrides ECR convention if set)"
  type        = string
  default     = ""
}

variable "enable_otel" {
  description = "Enable OpenTelemetry tracing"
  type        = bool
  default     = false
}

variable "otel_collector_endpoint" {
  description = "OTEL Collector endpoint for tracing"
  type        = string
  default     = ""
}

variable "command" {
  description = "Container command override (uses image default when null)"
  type        = list(string)
  default     = null
}

variable "entry_point" {
  description = "Container entryPoint override (uses image default when null)"
  type        = list(string)
  default     = null
}
