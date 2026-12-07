# Architecture Overview

## Infrastructure Design

GoodLoan uses a multi-environment AWS infrastructure managed by Terraform.

### Environments

| Environment | VPC CIDR       | AZs | Purpose                 |
|-------------|----------------|-----|-------------------------|
| Staging     | `10.1.0.0/16`  | 2   | Development and testing |
| Production  | `10.2.0.0/16`  | 3   | Live customer traffic   |

### Core Components

See the architecture diagram: [architecture-overview.puml](diagrams/architecture-overview.puml)

To render the PlantUML diagram, use a PlantUML viewer or the PlantUML extension in your IDE.

### Optional Components

Some infrastructure components are conditionally deployed based on feature flags:

| Component     | Flag                   | Staging | Production |
|---------------|------------------------|---------|------------|
| Bastion/VPN   | `enable_bastion`       | Yes     | Yes        |
| Observability | `enable_observability` | Yes     | Yes        |

### Terraform Directory Structure

```
terraform/
├── bootstrap/           # Initial setup (S3 backend, DynamoDB lock table)
├── shared/              # Cross-environment resources (IAM for CI/CD, ECR)
├── policies/            # Sentinel/OPA policies (planned)
├── modules/
│   ├── networking/      # VPC, subnets, NAT gateway, VPC Flow Logs
│   ├── ecs-cluster/     # ECS cluster, ALB, service discovery
│   ├── ecs-service/     # Reusable ECS service definition
│   ├── database/        # RDS PostgreSQL instances (sales + auth)
│   ├── bastion/         # VPN gateway (L2TP/IPSec)
│   ├── ecr/             # Container image repositories
│   ├── frontend-cdn/    # S3 + CloudFront for static assets
│   └── observability/   # OpenSearch, AWS Managed Prometheus/Grafana, OTEL Collector
├── staging/             # Staging environment configuration
└── production/          # Production environment configuration
```

### Service Discovery

Internal services communicate via AWS Cloud Map using the `{environment}.local` namespace:

- `backend.staging.local` / `backend.production.local`
- `calculations.staging.local` / `calculations.production.local`
- `otel-collector.staging.local` / `otel-collector.production.local`
- `opensearch.staging.local` / `opensearch.production.local`

### Security Layers

1. **Network**: VPC isolation, private subnets for workloads, VPC Flow Logs
2. **Access**: VPN required for internal resources (RDS, OpenSearch)
3. **Encryption**: TLS everywhere, encryption at rest for RDS and OpenSearch
4. **Secrets**: AWS Secrets Manager for credentials (database passwords, VPN secrets, OpenSearch admin)
5. **Logging**: CloudWatch Logs for ECS containers, VPC Flow Logs for network traffic
