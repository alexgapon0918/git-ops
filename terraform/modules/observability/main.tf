# Observability module - OpenSearch, Prometheus, Grafana, OTEL Collector
# Provides centralized logging, metrics, and tracing

# ============================================================================
# OpenSearch Domain (ELK-compatible) for Logs and Traces
# ============================================================================

resource "aws_opensearch_domain" "main" {
  domain_name    = "${var.name_prefix}-logs"
  engine_version = "OpenSearch_2.11"

  cluster_config {
    instance_type          = var.environment == "production" ? "t3.medium.search" : "t3.small.search"
    instance_count         = var.environment == "production" ? 2 : 1
    zone_awareness_enabled = var.environment == "production" ? true : false

    dynamic "zone_awareness_config" {
      for_each = var.environment == "production" ? [1] : []
      content {
        availability_zone_count = 2
      }
    }
  }

  ebs_options {
    ebs_enabled = true
    volume_size = var.environment == "production" ? 100 : 20
    volume_type = "gp3"
  }

  encrypt_at_rest {
    enabled = true
  }

  node_to_node_encryption {
    enabled = true
  }

  domain_endpoint_options {
    enforce_https       = true
    tls_security_policy = "Policy-Min-TLS-1-2-2019-07"
  }

  # VPC configuration for private access
  vpc_options {
    subnet_ids         = var.environment == "production" ? slice(var.private_subnet_ids, 0, 2) : [var.private_subnet_ids[0]]
    security_group_ids = [aws_security_group.opensearch.id]
  }

  # No fine-grained access control — VPN-only access via security groups
  advanced_security_options {
    enabled = false
  }

  # For VPC-mode domains, access is controlled by security groups
  # The access policy allows all access, security groups handle network restrictions
  access_policies = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          AWS = "*"
        }
        Action   = "es:*"
        Resource = "arn:aws:es:${var.aws_region}:${data.aws_caller_identity.current.account_id}:domain/${var.name_prefix}-logs/*"
      }
    ]
  })

  tags = {
    Name        = "${var.name_prefix}-opensearch"
    Environment = var.environment
  }

  depends_on = [time_sleep.wait_for_slr]
}

# Service-linked role for OpenSearch VPC access
# The service name is "es.amazonaws.com" for OpenSearch/Elasticsearch
resource "aws_iam_service_linked_role" "opensearch" {
  aws_service_name = "es.amazonaws.com"

  lifecycle {
    ignore_changes = all
  }
}

# Wait for SLR to propagate before creating OpenSearch domain
resource "time_sleep" "wait_for_slr" {
  depends_on      = [aws_iam_service_linked_role.opensearch]
  create_duration = "10s"
}

# Random password for OpenSearch admin
resource "random_password" "opensearch_admin" {
  length  = 24
  special = true
  # OpenSearch requires at least one uppercase, lowercase, number, and special char
  override_special = "!@#$%^&*"
}

# Store OpenSearch credentials in Secrets Manager
resource "aws_secretsmanager_secret" "opensearch_admin" {
  name                    = "${var.environment}/opensearch-admin"
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "opensearch_admin" {
  secret_id = aws_secretsmanager_secret.opensearch_admin.id
  secret_string = jsonencode({
    username = "admin"
    password = random_password.opensearch_admin.result
    endpoint = aws_opensearch_domain.main.endpoint
  })
}

# Human-friendly DNS record for OpenSearch in service discovery namespace
# Accessible as opensearch.staging.local (or opensearch.production.local)
resource "aws_service_discovery_service" "opensearch" {
  name = "opensearch"

  dns_config {
    namespace_id = var.service_discovery_namespace_id

    dns_records {
      ttl  = 300
      type = "CNAME"
    }

    routing_policy = "WEIGHTED"
  }
}

resource "aws_service_discovery_instance" "opensearch" {
  instance_id = "opensearch-main"
  service_id  = aws_service_discovery_service.opensearch.id

  attributes = {
    AWS_INSTANCE_CNAME = aws_opensearch_domain.main.endpoint
  }
}

# Security group for OpenSearch
resource "aws_security_group" "opensearch" {
  name        = "${var.name_prefix}-opensearch-sg"
  description = "Security group for OpenSearch domain"
  vpc_id      = var.vpc_id

  ingress {
    description     = "HTTPS from ECS tasks"
    from_port       = 443
    to_port         = 443
    protocol        = "tcp"
    security_groups = [var.ecs_security_group_id]
  }

  ingress {
    description = "HTTPS from VPC"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  ingress {
    description = "HTTPS from VPN clients"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.vpn_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name        = "${var.name_prefix}-opensearch-sg"
    Environment = var.environment
  }
}

# ============================================================================
# AWS Managed Prometheus
# ============================================================================

resource "aws_prometheus_workspace" "main" {
  alias = "${var.name_prefix}-prometheus"

  tags = {
    Name        = "${var.name_prefix}-prometheus"
    Environment = var.environment
  }
}

# ============================================================================
# AWS Managed Grafana
# ============================================================================

# Service-linked role required for Grafana to discover IAM Identity Center
resource "aws_iam_service_linked_role" "grafana" {
  count            = var.enable_grafana ? 1 : 0
  aws_service_name = "grafana.amazonaws.com"
}

resource "aws_grafana_workspace" "main" {
  count = var.enable_grafana ? 1 : 0

  name                     = "${var.name_prefix}-grafana"
  account_access_type      = "CURRENT_ACCOUNT"
  authentication_providers = ["AWS_SSO"]
  permission_type          = "SERVICE_MANAGED"
  role_arn                 = aws_iam_role.grafana[0].arn

  depends_on = [aws_iam_service_linked_role.grafana]

  data_sources = ["PROMETHEUS", "CLOUDWATCH", "XRAY"]

  configuration = jsonencode({
    plugins = {
      pluginAdminEnabled = true
    }
    unifiedAlerting = {
      enabled = true
    }
  })

  tags = {
    Name        = "${var.name_prefix}-grafana"
    Environment = var.environment
  }
}

# IAM role for Grafana
resource "aws_iam_role" "grafana" {
  count = var.enable_grafana ? 1 : 0
  name  = "${var.name_prefix}-grafana-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "grafana.amazonaws.com"
        }
      }
    ]
  })

  tags = {
    Name        = "${var.name_prefix}-grafana-role"
    Environment = var.environment
  }
}

# Grafana policy for Prometheus access
resource "aws_iam_role_policy" "grafana_prometheus" {
  count = var.enable_grafana ? 1 : 0
  name  = "${var.name_prefix}-grafana-prometheus"
  role  = aws_iam_role.grafana[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "aps:ListWorkspaces",
          "aps:DescribeWorkspace",
          "aps:QueryMetrics",
          "aps:GetLabels",
          "aps:GetSeries",
          "aps:GetMetricMetadata"
        ]
        Resource = "*"
      }
    ]
  })
}

# Grafana policy for CloudWatch access
resource "aws_iam_role_policy" "grafana_cloudwatch" {
  count = var.enable_grafana ? 1 : 0
  name  = "${var.name_prefix}-grafana-cloudwatch"
  role  = aws_iam_role.grafana[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "cloudwatch:DescribeAlarmsForMetric",
          "cloudwatch:DescribeAlarmHistory",
          "cloudwatch:DescribeAlarms",
          "cloudwatch:ListMetrics",
          "cloudwatch:GetMetricData",
          "cloudwatch:GetInsightRuleReport"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "logs:DescribeLogGroups",
          "logs:GetLogGroupFields",
          "logs:StartQuery",
          "logs:StopQuery",
          "logs:GetQueryResults",
          "logs:GetLogEvents"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "ec2:DescribeTags",
          "ec2:DescribeInstances",
          "ec2:DescribeRegions"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "tag:GetResources"
        ]
        Resource = "*"
      }
    ]
  })
}

# ============================================================================
# OTEL Collector ECS Service
# ============================================================================

# OTEL Collector task definition
resource "aws_ecs_task_definition" "otel_collector" {
  family                   = "${var.name_prefix}-otel-collector"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = var.execution_role_arn
  task_role_arn            = aws_iam_role.otel_collector.arn

  container_definitions = jsonencode([
    {
      name  = "otel-collector"
      image = "otel/opentelemetry-collector-contrib:0.144.0"

      command = ["--config", "env:AOT_CONFIG_CONTENT"]

      portMappings = [
        {
          containerPort = 4317
          protocol      = "tcp"
          name          = "otlp-grpc"
        },
        {
          containerPort = 4318
          protocol      = "tcp"
          name          = "otlp-http"
        }
      ]

      environment = [
        {
          name  = "AWS_REGION"
          value = var.aws_region
        },
        {
          name  = "AMP_REMOTE_WRITE_ENDPOINT"
          value = "${aws_prometheus_workspace.main.prometheus_endpoint}api/v1/remote_write"
        },
        {
          name  = "OPENSEARCH_ENDPOINT"
          value = "https://${aws_opensearch_domain.main.endpoint}"
        },
        {
          name  = "AOT_CONFIG_CONTENT"
          value = file("${path.module}/otel-config.yaml")
        }
      ]

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = var.log_group_name
          "awslogs-region"        = var.aws_region
          "awslogs-stream-prefix" = "otel-collector"
        }
      }

      # Note: AWS OTEL Collector image doesn't have curl/wget for health checks
      # The container exit code serves as the health indicator
    }
  ])

  tags = {
    Name        = "${var.name_prefix}-otel-collector"
    Environment = var.environment
  }
}

# OTEL Collector ECS service
resource "aws_ecs_service" "otel_collector" {
  name            = "${var.name_prefix}-otel-collector"
  cluster         = var.cluster_id
  task_definition = aws_ecs_task_definition.otel_collector.arn
  desired_count   = 1
  launch_type     = "FARGATE"

  network_configuration {
    subnets          = var.private_subnet_ids
    security_groups  = [aws_security_group.otel_collector.id]
    assign_public_ip = false
  }

  service_registries {
    registry_arn = aws_service_discovery_service.otel_collector.arn
  }

  # Attach to ALB target group for browser telemetry
  load_balancer {
    target_group_arn = var.otel_target_group_arn
    container_name   = "otel-collector"
    container_port   = 4318
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  tags = {
    Name        = "${var.name_prefix}-otel-collector"
    Environment = var.environment
  }
}

# Service discovery for OTEL Collector
resource "aws_service_discovery_service" "otel_collector" {
  name = "otel-collector"

  dns_config {
    namespace_id = var.service_discovery_namespace_id

    dns_records {
      ttl  = 10
      type = "A"
    }

    routing_policy = "MULTIVALUE"
  }

  health_check_custom_config {
    failure_threshold = 1
  }
}

# Security group for OTEL Collector
resource "aws_security_group" "otel_collector" {
  name        = "${var.name_prefix}-otel-collector-sg"
  description = "Security group for OTEL Collector"
  vpc_id      = var.vpc_id

  ingress {
    description     = "OTLP gRPC from ECS tasks"
    from_port       = 4317
    to_port         = 4317
    protocol        = "tcp"
    security_groups = [var.ecs_security_group_id]
  }

  ingress {
    description     = "OTLP HTTP from ECS tasks"
    from_port       = 4318
    to_port         = 4318
    protocol        = "tcp"
    security_groups = [var.ecs_security_group_id]
  }

  ingress {
    description     = "OTLP HTTP from ALB (browser telemetry)"
    from_port       = 4318
    to_port         = 4318
    protocol        = "tcp"
    security_groups = [var.alb_security_group_id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name        = "${var.name_prefix}-otel-collector-sg"
    Environment = var.environment
  }
}

# IAM role for OTEL Collector
resource "aws_iam_role" "otel_collector" {
  name = "${var.name_prefix}-otel-collector-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }
      }
    ]
  })

  tags = {
    Name        = "${var.name_prefix}-otel-collector-role"
    Environment = var.environment
  }
}

# OTEL Collector policy for Prometheus remote write
resource "aws_iam_role_policy" "otel_prometheus" {
  name = "${var.name_prefix}-otel-prometheus"
  role = aws_iam_role.otel_collector.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "aps:RemoteWrite"
        ]
        Resource = aws_prometheus_workspace.main.arn
      }
    ]
  })
}

# OTEL Collector policy for OpenSearch access
resource "aws_iam_role_policy" "otel_opensearch" {
  name = "${var.name_prefix}-otel-opensearch"
  role = aws_iam_role.otel_collector.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "es:ESHttp*"
        ]
        Resource = "${aws_opensearch_domain.main.arn}/*"
      }
    ]
  })
}

# OTEL Collector policy for reading secrets
resource "aws_iam_role_policy" "otel_secrets" {
  name = "${var.name_prefix}-otel-secrets"
  role = aws_iam_role.otel_collector.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "secretsmanager:GetSecretValue"
        ]
        Resource = aws_secretsmanager_secret.opensearch_admin.arn
      }
    ]
  })
}

# Data source for current account
data "aws_caller_identity" "current" {}
