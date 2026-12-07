# Lambda module — first-orion-precallsales + url-mapping + HTTP API Gateway v2
# Deployed as zip (not container). Code updated by goodloan-ai/lambdas CI/CD.

# ── IAM execution role ────────────────────────────────────────────────────────
resource "aws_iam_role" "lambda_exec" {
  name = "${var.name_prefix}-lambda-exec"
  path = "/lambda/"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = {
    Name        = "${var.name_prefix}-lambda-exec"
    Environment = var.environment
  }
}

resource "aws_iam_role_policy" "lambda_logs" {
  name = "${var.name_prefix}-lambda-logs"
  role = aws_iam_role.lambda_exec.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "logs:CreateLogGroup",
        "logs:CreateLogStream",
        "logs:PutLogEvents",
      ]
      Resource = "arn:aws:logs:*:*:*"
    }]
  })
}

resource "aws_iam_role_policy" "lambda_secrets" {
  name = "${var.name_prefix}-lambda-secrets"
  role = aws_iam_role.lambda_exec.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue"]
      Resource = "arn:aws:secretsmanager:*:*:secret:${var.environment}/*"
    }]
  })
}

# VPC-connected Lambdas need ENI management permissions
resource "aws_iam_role_policy_attachment" "lambda_vpc" {
  count      = var.enable_otel ? 1 : 0
  role       = aws_iam_role.lambda_exec.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole"
}

# ── Lambda security group (VPC mode) ─────────────────────────────────────────
resource "aws_security_group" "lambda" {
  count       = var.enable_otel ? 1 : 0
  name_prefix = "${var.name_prefix}-lambda-"
  description = "Security group for Lambda functions in VPC"
  vpc_id      = var.vpc_id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name        = "${var.name_prefix}-lambda-sg"
    Environment = var.environment
  }
}

# Allow Lambda SG to reach OTEL Collector on port 4318 (HTTP)
resource "aws_security_group_rule" "otel_collector_from_lambda" {
  count                    = var.enable_otel ? 1 : 0
  type                     = "ingress"
  from_port                = 4318
  to_port                  = 4318
  protocol                 = "tcp"
  security_group_id        = var.otel_collector_security_group_id
  source_security_group_id = aws_security_group.lambda[0].id
  description              = "OTLP HTTP from Lambda functions"
}

# ── OTEL configuration (shared by all Lambdas) ───────────────────────────────
locals {
  otel_layers = var.enable_otel ? [var.adot_layer_arn] : []

  otel_vpc_config = var.enable_otel ? {
    subnet_ids         = var.private_subnet_ids
    security_group_ids = [aws_security_group.lambda[0].id]
  } : null

  otel_env_first_orion = var.enable_otel ? {
    AWS_LAMBDA_EXEC_WRAPPER                          = "/opt/otel-handler"
    OTEL_SERVICE_NAME                                = "${var.name_prefix}-first-orion-precallsales"
    OTEL_EXPORTER_OTLP_ENDPOINT                      = "http://otel-collector.${var.environment}.local:4318"
    OTEL_EXPORTER_OTLP_PROTOCOL                      = "http/protobuf"
    OTEL_TRACES_EXPORTER                             = "otlp"
    OTEL_METRICS_EXPORTER                            = "otlp"
    OTEL_LOGS_EXPORTER                               = "otlp"
    OTEL_PYTHON_LOGGING_AUTO_INSTRUMENTATION_ENABLED = "true"
    OTEL_RESOURCE_ATTRIBUTES                         = "deployment.environment=${var.environment}"
  } : {}

  otel_env_url_mapping = var.enable_otel ? {
    AWS_LAMBDA_EXEC_WRAPPER                          = "/opt/otel-handler"
    OTEL_SERVICE_NAME                                = "${var.name_prefix}-url-mapping"
    OTEL_EXPORTER_OTLP_ENDPOINT                      = "http://otel-collector.${var.environment}.local:4318"
    OTEL_EXPORTER_OTLP_PROTOCOL                      = "http/protobuf"
    OTEL_TRACES_EXPORTER                             = "otlp"
    OTEL_METRICS_EXPORTER                            = "otlp"
    OTEL_LOGS_EXPORTER                               = "otlp"
    OTEL_PYTHON_LOGGING_AUTO_INSTRUMENTATION_ENABLED = "true"
    OTEL_RESOURCE_ATTRIBUTES                         = "deployment.environment=${var.environment}"
  } : {}
}

# ── First Orion pre-call Lambda ───────────────────────────────────────────────
resource "aws_lambda_function" "first_orion_precallsales" {
  function_name = "${var.name_prefix}-first-orion-precallsales"
  role          = aws_iam_role.lambda_exec.arn
  runtime       = "python3.12"
  handler       = "handler.handler"
  timeout       = 3
  memory_size   = 128

  layers = local.otel_layers

  # Placeholder zip — replaced on first deploy by goodloan-ai/lambdas CI/CD
  filename         = data.archive_file.placeholder.output_path
  source_code_hash = data.archive_file.placeholder.output_base64sha256

  dynamic "vpc_config" {
    for_each = local.otel_vpc_config != null ? [local.otel_vpc_config] : []
    content {
      subnet_ids         = vpc_config.value.subnet_ids
      security_group_ids = vpc_config.value.security_group_ids
    }
  }

  environment {
    variables = merge(
      { ENV = var.environment },
      local.otel_env_first_orion,
    )
  }

  lifecycle { ignore_changes = [filename, source_code_hash] }

  tags = {
    Name        = "${var.name_prefix}-first-orion-precallsales"
    Environment = var.environment
  }
}

# ── URL Mapping Lambda ────────────────────────────────────────────────────────
resource "aws_lambda_function" "url_mapping" {
  function_name = "${var.name_prefix}-url-mapping"
  role          = aws_iam_role.lambda_exec.arn
  runtime       = "python3.12"
  handler       = "handler.handler"
  timeout       = 3
  memory_size   = 128

  layers = local.otel_layers

  filename         = data.archive_file.placeholder.output_path
  source_code_hash = data.archive_file.placeholder.output_base64sha256

  dynamic "vpc_config" {
    for_each = local.otel_vpc_config != null ? [local.otel_vpc_config] : []
    content {
      subnet_ids         = vpc_config.value.subnet_ids
      security_group_ids = vpc_config.value.security_group_ids
    }
  }

  environment {
    variables = merge(
      { ENV = var.environment },
      local.otel_env_url_mapping,
    )
  }

  lifecycle { ignore_changes = [filename, source_code_hash] }

  tags = {
    Name        = "${var.name_prefix}-url-mapping"
    Environment = var.environment
  }
}

# Minimal placeholder so Terraform can create the function without a real zip
data "archive_file" "placeholder" {
  type        = "zip"
  output_path = "${path.module}/placeholder.zip"
  source {
    content  = "def handler(event, context): return {'statusCode': 200}"
    filename = "handler.py"
  }
}

# ── HTTP API Gateway v2 ───────────────────────────────────────────────────────
resource "aws_apigatewayv2_api" "fo_call_auth" {
  name          = "${var.name_prefix}-fo-call-auth"
  protocol_type = "HTTP"

  tags = {
    Name        = "${var.name_prefix}-fo-call-auth"
    Environment = var.environment
  }
}

resource "aws_apigatewayv2_integration" "fo" {
  api_id                 = aws_apigatewayv2_api.fo_call_auth.id
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.first_orion_precallsales.invoke_arn
  payload_format_version = "2.0"
}

resource "aws_apigatewayv2_route" "fo_default" {
  api_id    = aws_apigatewayv2_api.fo_call_auth.id
  route_key = "$default"
  target    = "integrations/${aws_apigatewayv2_integration.fo.id}"
}

resource "aws_apigatewayv2_stage" "fo_default" {
  api_id      = aws_apigatewayv2_api.fo_call_auth.id
  name        = "$default"
  auto_deploy = true
}

# Allow API Gateway to invoke the Lambda
resource "aws_lambda_permission" "api_gw" {
  statement_id  = "AllowAPIGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.first_orion_precallsales.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.fo_call_auth.execution_arn}/*"
}
