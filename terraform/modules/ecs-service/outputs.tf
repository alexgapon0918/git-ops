# ECS Service module outputs

output "service_id" {
  description = "ECS service ID"
  value       = aws_ecs_service.main.id
}

output "service_name" {
  description = "ECS service name"
  value       = aws_ecs_service.main.name
}

output "task_definition_arn" {
  description = "Task definition ARN"
  value       = aws_ecs_task_definition.main.arn
}

output "service_discovery_arn" {
  description = "Service discovery service ARN"
  value       = aws_service_discovery_service.main.arn
}

output "service_discovery_name" {
  description = "Service discovery name for internal access"
  value       = "${var.service_name}.${var.environment}.local"
}

output "target_group_arn" {
  description = "Target group ARN (empty if internal_only)"
  value       = var.internal_only ? "" : aws_lb_target_group.main[0].arn
}
