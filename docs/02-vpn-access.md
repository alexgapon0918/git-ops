# VPN Access

## Overview

Internal resources (OpenSearch, RDS, ECS tasks) are only accessible via VPN. The bastion host runs an L2TP/IPSec VPN server using openswan and xl2tpd on Amazon Linux 2.

## Connection Details

### Staging

| Setting | Value |
|---------|-------|
| **Server** | `staging-bastion.gdln-app.com` |
| **Type** | L2TP over IPSec |
| **Username** | `vpnuser` |
| **Password** | Stored in AWS Secrets Manager: `staging/vpn-pass` |
| **Shared Secret (PSK)** | Stored in AWS Secrets Manager: `staging/vpn-ipsec-secret` |

### Production

| Setting | Value |
|---------|-------|
| **Server** | `bastion.gdln-app.com` |
| **Type** | L2TP over IPSec |
| **Username** | `vpnuser` |
| **Password** | Stored in AWS Secrets Manager: `production/vpn-pass` |
| **Shared Secret (PSK)** | Stored in AWS Secrets Manager: `production/vpn-ipsec-secret` |

### Technical Details

- **Authentication**: MSCHAPv2 (via CHAP with `require-mschap-v2`)
- **VPN Gateway IP**: `10.0.5.1` (L2TP virtual IP)
- **VPN Client IP Range**: `10.0.5.2` - `10.0.5.100`
- **DNS Server**: Automatically configured to VPC DNS (VPC CIDR base + 2, e.g., `10.1.0.2` for staging VPC `10.1.0.0/16`)

## Retrieving Credentials

```bash
# Staging VPN password
aws secretsmanager get-secret-value --secret-id staging/vpn-pass --query 'SecretString' --output text

# Staging IPSec PSK
aws secretsmanager get-secret-value --secret-id staging/vpn-ipsec-secret --query 'SecretString' --output text

# Production VPN password
aws secretsmanager get-secret-value --secret-id production/vpn-pass --query 'SecretString' --output text

# Production IPSec PSK
aws secretsmanager get-secret-value --secret-id production/vpn-ipsec-secret --query 'SecretString' --output text
```

## macOS Setup

1. **System Preferences** > **Network** > **+**
2. Interface: **VPN**
3. VPN Type: **L2TP over IPSec**
4. Service Name: `GDLN - staging` (or production)
5. Enter server address and account name
6. **Authentication Settings**:
   - Password: (from Secrets Manager)
   - Shared Secret: (from Secrets Manager)
7. **Advanced** > **Send all traffic over VPN connection** (optional)

## What's Accessible via VPN

Once connected, you can access internal resources via AWS Service Discovery DNS names:

| Resource                         | Address (Staging)                                                        | Address (Production)                                                        |
|----------------------------------|--------------------------------------------------------------------------|-----------------------------------------------------------------------------|
| OpenSearch Dashboards            | `https://opensearch.staging.local/_dashboards`                           | `https://opensearch.production.local/_dashboards`                           |
| RDS (Auth DB)                    | `goodloan-staging-rds-auth.<random>.us-east-1.rds.amazonaws.com:5432`    | `goodloan-production-rds-auth.<random>.us-east-1.rds.amazonaws.com:5432`    |
| RDS (Sales DB)                   | `goodloan-staging-rds-sales.<random>.us-east-1.rds.amazonaws.com:5432`   | `goodloan-production-rds-sales.<random>.us-east-1.rds.amazonaws.com:5432`   |
| ECS Services (Service Discovery) | `<service>.staging.local`                                                | `<service>.production.local`                                                |

**Notes:**

- Replace `<random>` with the actual RDS random suffix from terraform outputs or AWS Console.
- OpenSearch uses a CNAME service discovery entry pointing to the actual AWS OpenSearch domain endpoint.
- ECS services like `backend` and `calculations` are accessible via service discovery (e.g., `backend.staging.local`).

## Emergency SSH Access

For emergency bastion access, SSH is available on port 22 (restricted by CIDR in production):

```bash
# Retrieve SSH private key
aws secretsmanager get-secret-value --secret-id staging/bastion-pk --query 'SecretString' --output text > bastion-key.pem
chmod 600 bastion-key.pem

# Connect to bastion
ssh -i bastion-key.pem ec2-user@staging-bastion.gdln-app.com
```

For production, use `production/bastion-pk` and `bastion.gdln-app.com`.

## Troubleshooting

### Connection Refused

- Verify bastion instance is running (`aws ec2 describe-instances`)
- Check security group allows UDP 500, 4500, 1701

### DNS Not Resolving

- VPN must be connected for `*.staging.local` or `*.production.local` names
- VPC DNS server is automatically configured by the VPN
- Verify your assigned IP is in the `10.0.5.x` range

### IPSec Errors

- Verify PSK is correct (special characters must be exact)
- Check `ipsec verify` on bastion for configuration issues

### Authentication Failures

- The VPN uses MSCHAPv2 authentication
- Ensure your VPN client supports CHAP/MSCHAPv2
- Some older macOS versions may require enabling L2TP in System Preferences > Security

### Checking VPN Server Status (via SSH)

```bash
# Check IPSec status
sudo ipsec status

# Check xl2tpd status
sudo systemctl status xl2tpd

# View VPN logs
sudo journalctl -u ipsec -u xl2tpd -f
```
