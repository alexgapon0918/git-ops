# ECR module outputs

output "backend_repository_url" {
  description = "Backend ECR repository URL"
  value       = aws_ecr_repository.backend.repository_url
}

output "backend_repository_arn" {
  description = "Backend ECR repository ARN"
  value       = aws_ecr_repository.backend.arn
}

output "calculations_repository_url" {
  description = "Calculations ECR repository URL"
  value       = aws_ecr_repository.calculations.repository_url
}

output "calculations_repository_arn" {
  description = "Calculations ECR repository ARN"
  value       = aws_ecr_repository.calculations.arn
}
