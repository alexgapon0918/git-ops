variable "name_prefix" {
  description = "Prefix for all resource names (e.g. goodloan-staging)"
  type        = string
}

variable "environment" {
  description = "Deployment environment (staging or production)"
  type        = string
}
