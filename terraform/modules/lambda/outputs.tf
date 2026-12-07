output "first_orion_function_name" {
  description = "Lambda function name for first-orion-precallsales"
  value       = aws_lambda_function.first_orion_precallsales.function_name
}

output "fo_call_auth_endpoint" {
  description = "HTTP API Gateway endpoint URL for first-orion-precallsales"
  value       = aws_apigatewayv2_stage.fo_default.invoke_url
}

output "url_mapping_function_name" {
  description = "Lambda function name for url-mapping"
  value       = aws_lambda_function.url_mapping.function_name
}
