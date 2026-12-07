# Database

## RDS Instances

### Staging

| Database | Purpose | Instance Class | Storage |
|----------|---------|----------------|---------|
| `goodloan-staging-rds-auth` | Authentication data | db.t3.micro | 20GB gp3 (auto-scales to 100GB) |
| `goodloan-staging-rds-sales` | Sales/business data | db.t3.micro | 20GB gp3 (auto-scales to 100GB) |

### Production

| Database | Purpose | Instance Class | Storage |
|----------|---------|----------------|---------|
| `goodloan-production-rds-auth` | Authentication data | db.t3.small | 20GB gp3 (auto-scales to 100GB) |
| `goodloan-production-rds-sales` | Sales/business data | db.t3.small | 20GB gp3 (auto-scales to 100GB) |

## Connection Details

### Staging Auth Database

| Setting | Value |
|---------|-------|
| **Engine** | PostgreSQL 17 |
| **Endpoint** | `goodloan-staging-rds-auth.*.us-east-1.rds.amazonaws.com` |
| **Port** | 5432 |
| **Database** | `auth` |
| **Username** | `goodloan_admin` |
| **Password** | Secrets Manager: `staging/rds-password` |

### Staging Sales Database

| Setting | Value |
|---------|-------|
| **Engine** | PostgreSQL 17 |
| **Endpoint** | `goodloan-staging-rds-sales.*.us-east-1.rds.amazonaws.com` |
| **Port** | 5432 |
| **Database** | `sales` |
| **Username** | `goodloan_admin` |
| **Password** | Secrets Manager: `staging/rds-password` |

### Production Auth Database

| Setting | Value |
|---------|-------|
| **Engine** | PostgreSQL 17 |
| **Endpoint** | `goodloan-production-rds-auth.*.us-east-1.rds.amazonaws.com` |
| **Port** | 5432 |
| **Database** | `auth` |
| **Username** | `goodloan_admin` |
| **Password** | Secrets Manager: `production/rds-password` |

### Production Sales Database

| Setting | Value |
|---------|-------|
| **Engine** | PostgreSQL 17 |
| **Endpoint** | `goodloan-production-rds-sales.*.us-east-1.rds.amazonaws.com` |
| **Port** | 5432 |
| **Database** | `sales` |
| **Username** | `goodloan_admin` |
| **Password** | Secrets Manager: `production/rds-password` |

## Retrieving Credentials

```bash
# Get staging database password
aws secretsmanager get-secret-value \
  --secret-id staging/rds-password \
  --query 'SecretString' \
  --output text

# Get production database password
aws secretsmanager get-secret-value \
  --secret-id production/rds-password \
  --query 'SecretString' \
  --output text
```

## Connecting via VPN

1. Connect to VPN (see [VPN Access](02-vpn-access.md))
2. Use psql or your preferred client:

```bash
# From bastion or VPN-connected machine
psql -h goodloan-staging-rds-auth.xxxxx.us-east-1.rds.amazonaws.com \
     -U goodloan_admin \
     -d auth
```

## Connecting via Bastion (SSH Tunnel)

If VPN is unavailable, use SSH tunnel through bastion:

```bash
# Get bastion SSH key
aws secretsmanager get-secret-value \
  --secret-id staging/bastion-pk \
  --query 'SecretString' \
  --output text > bastion-key.pem
chmod 600 bastion-key.pem

# Create SSH tunnel
ssh -i bastion-key.pem \
    -L 5432:goodloan-staging-rds-auth.xxxxx.us-east-1.rds.amazonaws.com:5432 \
    ec2-user@staging-bastion.gdln-app.com

# In another terminal, connect to localhost:5432
psql -h localhost -U goodloan_admin -d auth
```

## Security

- **Encryption at rest**: Enabled (AWS managed key)
- **Encryption in transit**: TLS required
- **Network access**: Private subnets only
- **Security group**: Allows traffic from ECS tasks security group and VPN CIDR (10.0.5.0/24)
- **Multi-AZ**: Enabled for production only
- **Deletion protection**: Enabled for production only

## Query Logging

Query logging is enabled via a custom parameter group (`goodloan-{env}-pg17`):

| Setting                        | Value                                  |
|--------------------------------|----------------------------------------|
| **log_statement**              | `all` (logs all queries)               |
| **log_min_duration_statement** | `1000` (logs slow queries > 1 second)  |

View query logs in CloudWatch Logs or connect directly to PostgreSQL and query `pg_stat_statements`.

## Backups

| Setting | Staging | Production |
|---------|---------|------------|
| **Automated backups** | 1-day retention | 7-day retention |
| **Backup window** | 03:00-04:00 UTC | 03:00-04:00 UTC |
| **Maintenance window** | Mon 04:00-05:00 UTC | Mon 04:00-05:00 UTC |
| **Final snapshot** | Skipped | Required |

## Monitoring

CloudWatch metrics available:

- CPUUtilization
- DatabaseConnections
- FreeStorageSpace
- ReadIOPS / WriteIOPS

Performance Insights is enabled for production databases.
