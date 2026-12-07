# GoodLoan Infrastructure Documentation

## Table of Contents

| Document | Description |
|----------|-------------|
| [01 - Architecture](01-architecture.md) | Infrastructure design, components, and module structure |
| [02 - VPN Access](02-vpn-access.md) | How to connect to staging and production environments |
| [03 - Observability](03-observability.md) | OpenSearch, Prometheus, OTEL Collector setup |
| [04 - ECS Services](04-ecs-services.md) | Container services, deployment, and scaling |
| [05 - Database](05-database.md) | RDS PostgreSQL configuration and access |
| [06 - Networking](06-networking.md) | VPC, subnets, security groups, DNS |
| [07 - Secrets](07-secrets.md) | AWS Secrets Manager and credential management |
| [08 - CI/CD Operations](08-cicd-operations.md) | Terraform workflow, common operations |
| [09 - Quick Reference](09-quick-reference.md) | Cheat sheet with URLs, credentials, commands |

## Getting Started

### 1. Connect to VPN

Before accessing internal resources, connect to VPN:
- See [VPN Access](02-vpn-access.md) for setup instructions

### 2. Access OpenSearch Dashboards

Once connected via VPN, retrieve the endpoint and credentials from AWS Secrets Manager:

```bash
# Get OpenSearch endpoint and credentials
aws secretsmanager get-secret-value \
  --secret-id staging/opensearch-admin \
  --query 'SecretString' \
  --output text | jq
```

Then navigate to `https://<endpoint>/_dashboards` using the returned credentials.

See [Observability](03-observability.md) for detailed configuration and [Quick Reference](09-quick-reference.md) for additional commands.

### 3. Deploy Infrastructure Changes

```bash
cd terraform/staging
terraform init
terraform plan
terraform apply
```

## Environment Summary

| Environment | VPC CIDR | VPN Server | Status |
|-------------|----------|------------|--------|
| Staging | `10.1.0.0/16` | `staging-bastion.gdln-app.com` | Active |
| Production | `10.2.0.0/16` | `bastion.gdln-app.com` | Planned |

## Key Services

| Service | Staging Endpoint | Purpose |
|---------|------------------|---------|
| OpenSearch | `opensearch.staging.local` (VPN required) | Logs and traces |
| Prometheus | AWS Managed | Metrics |
| OTEL Collector | `otel-collector.staging.local:4317` | Telemetry ingestion (gRPC) |
| OTEL Collector | `otel-collector.staging.local:4318` | Telemetry ingestion (HTTP) |
| Backend API | `backend.staging.local` | Application backend |
| Calculations | `calculations.staging.local` | Loan calculations |

## Architecture Diagram

See [Architecture Overview](01-architecture.md) for the full infrastructure design, including a PlantUML diagram at `docs/diagrams/architecture-overview.puml`.

## Support

For infrastructure issues:
1. Check [Quick Reference](09-quick-reference.md) for common commands
2. Review [CI/CD Operations](08-cicd-operations.md) for troubleshooting
3. Check CloudWatch logs: `/aws/ecs/goodloan-staging`
4. Review [VPN Access](02-vpn-access.md) for connection troubleshooting
