# Quick Reference

This quick reference provides frequently-used URLs, credentials access commands, resource IDs, and common operations for both staging and production environments.

## Environment URLs

### Staging URLs

| Resource | URL/Endpoint |
|----------|--------------|
| Frontend | `https://staging-app.gdln-app.com` |
| API | `https://staging-api-v2.gdln-app.com/api/*` |
| OpenSearch | `https://opensearch.staging.local/_dashboards` (VPN required) |
| Bastion | `staging-bastion.gdln-app.com` |

### Production URLs

| Resource | URL/Endpoint |
|----------|--------------|
| Frontend | `https://app.gdln-app.com` |
| API | `https://api-v2.gdln-app.com/api/*` |
| OpenSearch | `https://opensearch.production.local/_dashboards` (VPN required) |
| Bastion | `bastion.gdln-app.com` |

## Credentials Quick Access

### Staging Credentials

```bash
# VPN Password
aws secretsmanager get-secret-value --secret-id staging/vpn-pass --query 'SecretString' --output text

# VPN PSK
aws secretsmanager get-secret-value --secret-id staging/vpn-ipsec-secret --query 'SecretString' --output text

# Database Password
aws secretsmanager get-secret-value --secret-id staging/rds-password --query 'SecretString' --output text

# OpenSearch Credentials
aws secretsmanager get-secret-value --secret-id staging/opensearch-admin --query 'SecretString' --output text | jq

# Bastion SSH Key
aws secretsmanager get-secret-value --secret-id staging/bastion-pk --query 'SecretString' --output text > bastion.pem && chmod 600 bastion.pem
```

### Production Credentials

```bash
# VPN Password
aws secretsmanager get-secret-value --secret-id production/vpn-pass --query 'SecretString' --output text

# VPN PSK
aws secretsmanager get-secret-value --secret-id production/vpn-ipsec-secret --query 'SecretString' --output text

# Database Password
aws secretsmanager get-secret-value --secret-id production/rds-password --query 'SecretString' --output text

# OpenSearch Credentials
aws secretsmanager get-secret-value --secret-id production/opensearch-admin --query 'SecretString' --output text | jq

# Bastion SSH Key
aws secretsmanager get-secret-value --secret-id production/bastion-pk --query 'SecretString' --output text > bastion-prod.pem && chmod 600 bastion-prod.pem
```

## OpenSearch Credentials

| Environment | Username | Password                                            |
|-------------|----------|-----------------------------------------------------|
| Staging     | `admin`  | Retrieve from Secrets Manager (see commands above)  |
| Production  | `admin`  | Retrieve from Secrets Manager (see commands above)  |

## VPN Configuration

| Environment | Server                          | Type            | Username  |
|-------------|---------------------------------|-----------------|-----------|
| Staging     | `staging-bastion.gdln-app.com`  | L2TP over IPSec | `vpnuser` |
| Production  | `bastion.gdln-app.com`          | L2TP over IPSec | `vpnuser` |

## Service Discovery Names

### Staging Service Discovery (*.staging.local)

| Service | DNS Name |
|---------|----------|
| Backend | `backend.staging.local` |
| Calculations | `calculations.staging.local` |
| OTEL Collector | `otel-collector.staging.local` |
| OpenSearch | `opensearch.staging.local` |

### Production Service Discovery (*.production.local)

| Service | DNS Name |
|---------|----------|
| Backend | `backend.production.local` |
| Calculations | `calculations.production.local` |
| OTEL Collector | `otel-collector.production.local` |
| OpenSearch | `opensearch.production.local` |

## AWS Resource IDs

### Staging Resources

| Resource | ID |
|----------|-----|
| VPC | `vpc-0f71e2f40ac05e2aa` |
| VPC CIDR | `10.1.0.0/16` |
| ECS Cluster | `goodloan-staging-ecs-cluster` |
| Prometheus | `ws-80e0ee0c-3822-4c89-8069-f90fdb5eb1ab` |
| OpenSearch | `goodloan-staging-logs` |

### Production Resources

| Resource | ID |
|----------|-----|
| VPC CIDR | `10.2.0.0/16` |
| ECS Cluster | `goodloan-production-ecs-cluster` |
| Prometheus | (Retrieve from AWS Console) |
| OpenSearch | `goodloan-production-logs` |

## Common Commands

### Terraform

```bash
# Staging
cd terraform/staging
terraform init
terraform plan
terraform apply

# Production
cd terraform/production
terraform init
terraform plan
terraform apply
```

### ECS Operations

**Staging ECS:**

```bash
# List services
aws ecs list-services --cluster goodloan-staging-ecs-cluster

# Describe service
aws ecs describe-services --cluster goodloan-staging-ecs-cluster --services goodloan-staging-backend

# Force redeploy
aws ecs update-service --cluster goodloan-staging-ecs-cluster --service goodloan-staging-backend --force-new-deployment

# View logs
aws logs tail /aws/ecs/goodloan-staging --follow
```

**Production ECS:**

```bash
# List services
aws ecs list-services --cluster goodloan-production-ecs-cluster

# Describe service
aws ecs describe-services --cluster goodloan-production-ecs-cluster --services goodloan-production-backend

# Force redeploy
aws ecs update-service --cluster goodloan-production-ecs-cluster --service goodloan-production-backend --force-new-deployment

# View logs
aws logs tail /aws/ecs/goodloan-production --follow
```

### Bastion/VPN Access

**Staging Bastion:**

```bash
# SSH to bastion
ssh -i bastion.pem ec2-user@staging-bastion.gdln-app.com

# Check VPN status
ssh -i bastion.pem ec2-user@staging-bastion.gdln-app.com "sudo ipsec verify"

# Restart VPN
ssh -i bastion.pem ec2-user@staging-bastion.gdln-app.com "sudo systemctl restart ipsec xl2tpd"
```

**Production Bastion:**

```bash
# SSH to bastion
ssh -i bastion-prod.pem ec2-user@bastion.gdln-app.com

# Check VPN status
ssh -i bastion-prod.pem ec2-user@bastion.gdln-app.com "sudo ipsec verify"

# Restart VPN
ssh -i bastion-prod.pem ec2-user@bastion.gdln-app.com "sudo systemctl restart ipsec xl2tpd"
```

### Database Access

```bash
# Staging - Connect via VPN
psql -h goodloan-staging-rds-auth.xxx.us-east-1.rds.amazonaws.com -U goodloan_admin -d auth

# Production - Connect via VPN
psql -h goodloan-production-rds-auth.xxx.us-east-1.rds.amazonaws.com -U goodloan_admin -d auth
```

## Port Reference

| Service | Port | Protocol |
|---------|------|----------|
| ALB HTTPS | 443 | TCP |
| Backend App | 8000 | TCP |
| Calculations App | 8080 | TCP |
| PostgreSQL | 5432 | TCP |
| OTEL gRPC | 4317 | TCP |
| OTEL HTTP | 4318 | TCP |
| AWS X-Ray | 2000 | UDP |
| OpenSearch | 443 | TCP |
| VPN IKE | 500 | UDP |
| VPN NAT-T | 4500 | UDP |
| VPN L2TP | 1701 | UDP |

## Environment Comparison

| Aspect | Staging | Production |
|--------|---------|------------|
| VPC CIDR | `10.1.0.0/16` | `10.2.0.0/16` |
| Availability Zones | 2 (us-east-1a, us-east-1b) | 3 (us-east-1a, us-east-1b, us-east-1c) |
| Backend Instances | 1 | 2+ (auto-scaling 2-6) |
| Calculations Instances | 1 | 2+ (auto-scaling 2-4) |
| Auto-scaling | Disabled | Enabled |
| URL Prefix | `staging-` | None |
