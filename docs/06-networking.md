# Networking

## VPC Configuration

| Environment | VPC CIDR       | Region    | AZs                     |
|-------------|----------------|-----------|-------------------------|
| Staging     | `10.1.0.0/16`  | us-east-1 | 2 (cost optimization)   |
| Production  | `10.2.0.0/16`  | us-east-1 | 3 (high availability)   |

## Subnets

Subnets are dynamically generated using `cidrsubnet()`:

- Public subnets: `cidrsubnet(vpc_cidr, 8, index)` where index = 0, 1, 2...
- Private subnets: `cidrsubnet(vpc_cidr, 8, index + 100)` where index = 0, 1, 2...

### Staging (2 AZs)

| Type | AZ | CIDR | Purpose |
|------|-----|------|---------|
| Public | us-east-1a | `10.1.0.0/24` | ALB, Bastion, NAT Gateway |
| Public | us-east-1b | `10.1.1.0/24` | ALB (multi-AZ) |
| Private | us-east-1a | `10.1.100.0/24` | ECS tasks, RDS, OpenSearch |
| Private | us-east-1b | `10.1.101.0/24` | ECS tasks, RDS (multi-AZ) |

### Production (3 AZs)

| Type | AZ | CIDR | Purpose |
|------|-----|------|---------|
| Public | us-east-1a | `10.2.0.0/24` | ALB, Bastion, NAT Gateway |
| Public | us-east-1b | `10.2.1.0/24` | ALB, NAT Gateway (multi-AZ) |
| Public | us-east-1c | `10.2.2.0/24` | ALB, NAT Gateway (multi-AZ) |
| Private | us-east-1a | `10.2.100.0/24` | ECS tasks, RDS, OpenSearch |
| Private | us-east-1b | `10.2.101.0/24` | ECS tasks, RDS (multi-AZ) |
| Private | us-east-1c | `10.2.102.0/24` | ECS tasks (multi-AZ) |

### Special CIDRs

| CIDR | Purpose |
|------|---------|
| `10.0.5.0/24` | VPN client IP pool |

## Internet Access

### Gateways

| Component        | Staging | Production | Purpose                        |
|------------------|---------|------------|--------------------------------|
| Internet Gateway | 1       | 1          | Public subnet internet access  |
| NAT Gateway      | 1       | 3 (per-AZ) | Private subnet outbound access |

### Public Resources

- Application Load Balancer
- Bastion host (VPN gateway)

### Private Resources (via NAT Gateway)

- ECS Fargate tasks
- Lambda functions (if any)

### No Internet Access

- RDS instances (private subnets, no NAT route for inbound)
- OpenSearch domain (VPC endpoint)

## Security Groups

### ALB Security Group

| Direction | Port | Source    | Purpose                   |
|-----------|------|-----------|---------------------------|
| Inbound   | 80   | 0.0.0.0/0 | HTTP (redirects to HTTPS) |
| Inbound   | 443  | 0.0.0.0/0 | HTTPS                     |
| Outbound  | All  | VPC CIDR  | Health checks to targets  |

### ECS Tasks Security Group

| Direction | Port      | Source    | Purpose                     |
|-----------|-----------|-----------|-----------------------------|
| Inbound   | 8000-8080 | ALB SG    | Application traffic         |
| Inbound   | 8000-8080 | Self      | Inter-service communication |
| Outbound  | All       | 0.0.0.0/0 | External API calls          |

### OTEL Collector Security Group

| Direction | Port | Source    | Purpose                |
|-----------|------|-----------|------------------------|
| Inbound   | 4317 | ECS SG    | OTLP gRPC              |
| Inbound   | 4318 | ECS SG    | OTLP HTTP              |
| Outbound  | All  | 0.0.0.0/0 | Prometheus, OpenSearch |

### RDS Security Group

| Direction | Port | Source   | Purpose                 |
|-----------|------|----------|-------------------------|
| Inbound   | 5432 | ECS SG   | Application connections |
| Inbound   | 5432 | VPN CIDR | Developer access        |

### OpenSearch Security Group

| Direction | Port | Source   | Purpose              |
|-----------|------|----------|----------------------|
| Inbound   | 443  | ECS SG   | OTEL/App connections |
| Inbound   | 443  | VPC CIDR | VPN access (via NAT) |

### Bastion Security Group

| Direction | Port | Protocol | Source    | Purpose             |
|-----------|------|----------|-----------|---------------------|
| Inbound   | 500  | UDP      | 0.0.0.0/0 | IKE/ISAKMP          |
| Inbound   | 4500 | UDP      | 0.0.0.0/0 | IPSec NAT-T         |
| Inbound   | 1701 | UDP      | 0.0.0.0/0 | L2TP                |
| Inbound   | 22   | TCP      | 0.0.0.0/0 | SSH (emergency)     |
| Outbound  | All  | All      | 0.0.0.0/0 | NAT for VPN clients |

## DNS

### Public DNS (Route53)

- Domain: `gdln-app.com`
- Zone: Looked up dynamically via Terraform data source (auto-created by domain registration)

| Record                            | Type | Target                  | Notes                              |
|-----------------------------------|------|-------------------------|------------------------------------|
| `staging-bastion.gdln-app.com`    | A    | Bastion public IP       | Staging bastion host               |
| `staging-app.gdln-app.com`        | A    | CloudFront distribution | Staging frontend                   |
| `bastion.gdln-app.com`            | A    | Bastion public IP       | Production (no prefix)             |
| `app.gdln-app.com`                | A    | CloudFront distribution | Production frontend (no prefix)    |

### Private DNS (Cloud Map)

Service discovery namespaces:

- Staging: `staging.local`
- Production: `production.local`

| Record                               | Type  | Target                  |
|--------------------------------------|-------|-------------------------|
| `backend.<env>.local`                | A     | ECS tasks               |
| `calculations.<env>.local`           | A     | ECS tasks               |
| `otel-collector.<env>.local`         | A     | ECS tasks               |
| `opensearch.<env>.local`             | CNAME | OpenSearch VPC endpoint |

## VPC Flow Logs

Enabled for all traffic, stored in CloudWatch:

| Environment | Log Group                                | Retention |
|-------------|------------------------------------------|-----------|
| Staging     | `/aws/vpc/goodloan-staging-flow-logs`    | 30 days   |
| Production  | `/aws/vpc/goodloan-production-flow-logs` | 30 days   |
