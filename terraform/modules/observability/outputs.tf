# Observability module outputs

output "opensearch_endpoint" {
  description = "OpenSearch domain endpoint"
  value       = aws_opensearch_domain.main.endpoint
}

output "opensearch_dashboard_endpoint" {
  description = "OpenSearch Dashboards endpoint"
  value       = aws_opensearch_domain.main.dashboard_endpoint
}

output "opensearch_domain_arn" {
  description = "OpenSearch domain ARN"
  value       = aws_opensearch_domain.main.arn
}

output "opensearch_credentials_secret_arn" {
  description = "Secrets Manager ARN for OpenSearch admin credentials"
  value       = aws_secretsmanager_secret.opensearch_admin.arn
}

output "prometheus_workspace_id" {
  description = "Prometheus workspace ID"
  value       = aws_prometheus_workspace.main.id
}

output "prometheus_endpoint" {
  description = "Prometheus workspace endpoint"
  value       = aws_prometheus_workspace.main.prometheus_endpoint
}

output "prometheus_remote_write_endpoint" {
  description = "Prometheus remote write endpoint"
  value       = "${aws_prometheus_workspace.main.prometheus_endpoint}api/v1/remote_write"
}

output "grafana_workspace_id" {
  description = "Grafana workspace ID"
  value       = var.enable_grafana ? aws_grafana_workspace.main[0].id : null
}

output "grafana_endpoint" {
  description = "Grafana workspace endpoint"
  value       = var.enable_grafana ? aws_grafana_workspace.main[0].endpoint : null
}

output "otel_collector_endpoint" {
  description = "OTEL Collector service discovery endpoint"
  value       = "otel-collector.${var.environment}.local"
}

output "otel_collector_security_group_id" {
  description = "OTEL Collector security group ID"
  value       = aws_security_group.otel_collector.id
}
