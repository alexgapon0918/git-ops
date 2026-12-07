variable "name_prefix" {
  description = "Prefix for all resource names (e.g. goodloan-staging)"
  type        = string
}

variable "environment" {
  description = "Deployment environment (staging or production)"
  type        = string
}

# ── OTEL observability (optional) ─────────────────────────────────────────────

variable "enable_otel" {
  description = "Enable ADOT Lambda layer and VPC config for OTEL telemetry"
  type        = bool
  default     = false
}

variable "vpc_id" {
  description = "VPC ID for Lambda security group (required when enable_otel = true)"
  type        = string
  default     = ""
}

variable "private_subnet_ids" {
  description = "Private subnet IDs for Lambda VPC config (required when enable_otel = true)"
  type        = list(string)
  default     = []
}

variable "otel_collector_security_group_id" {
  description = "OTEL Collector security group ID — Lambda SG ingress rule is added to allow port 4318"
  type        = string
  default     = ""
}

variable "adot_layer_arn" {
  description = "ARN of the AWS ADOT Lambda layer for Python auto-instrumentation"
  type        = string
  default     = "arn:aws:lambda:us-east-1:901920570463:layer:aws-otel-python-amd64-ver-1-25-0:1"
}
