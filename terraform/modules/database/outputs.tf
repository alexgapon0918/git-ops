# Database module outputs

output "sales_endpoint" {
  description = "Sales database endpoint"
  value       = aws_db_instance.sales.endpoint
}

output "sales_address" {
  description = "Sales database address (hostname only)"
  value       = aws_db_instance.sales.address
}

output "auth_endpoint" {
  description = "Auth database endpoint"
  value       = aws_db_instance.auth.endpoint
}

output "auth_address" {
  description = "Auth database address (hostname only)"
  value       = aws_db_instance.auth.address
}

output "db_password_secret_arn" {
  description = "Database password secret ARN"
  value       = aws_secretsmanager_secret.db_password.arn
}

output "security_group_id" {
  description = "RDS security group ID"
  value       = aws_security_group.rds.id
}

output "db_username" {
  description = "Database username"
  value       = "goodloan_admin"
}
