# CI/CD and Operations

## Terraform Workflow

### Local Development

```bash
cd terraform/staging

# Initialize
terraform init

# Plan changes
terraform plan -out=tfplan

# Apply changes
terraform apply tfplan

# Or auto-approve (use with caution)
terraform apply -auto-approve
```

### Atlantis

Atlantis is configured in `atlantis.yaml` for PR-based Terraform workflows:

**Workflow:**

1. Open PR with Terraform changes
2. Atlantis runs `terraform plan` automatically
3. Review plan in PR comments
4. Comment `atlantis apply` to apply changes
5. Merge PR after successful apply

**Environment-specific Requirements:**

- **Staging**: Requires PR approval before apply
- **Production**: Requires PR approval AND mergeable status before apply

**Configuration Details:**

- Terraform version: v1.5.0
- Parallel plans enabled, parallel applies disabled
- Auto-deletes source branch on merge
- Autoplan triggers on changes to `*.tf`, `*.tfvars`, `versions.json`, or `../modules/**/*.tf` files
- Production workflow uses `-lock=false` during plan and includes manual approval message

## GitHub Actions

### Terraform Lint (`.github/workflows/terraform-lint.yml`)

- **Trigger**: On PR (for `terraform/**` and workflow file changes) and push to main (for `terraform/**` changes)
- **Purpose**: Validate Terraform code quality
- **Checks**:
  - `terraform fmt -check -recursive` - formatting validation
  - `tflint` - linting for staging and production (v0.50.0)
  - `terraform validate` - configuration validation (with `-backend=false`)

### Deploy (`.github/workflows/deploy.yml`)

- **Trigger**: Repository dispatch from backend/calculations repos, or manual workflow dispatch
- **Purpose**: Automated deployment of services to ECS
- **Manual Inputs** (workflow_dispatch):
  - `environment`: staging or production
  - `component`: backend or calculations
  - `tag`: Image tag to deploy
- **Process**:
  1. Parses inputs (from repository_dispatch payload or manual inputs)
  2. Configures AWS credentials and logs into ECR
  3. Verifies ECR image exists (`goodloan-{component}:{tag}`)
  4. Updates `versions.json` with new image tag
  5. Runs `terraform plan` then `terraform apply` (only if plan succeeds)
  6. Commits version update to repository
  7. Notifies Slack on success/failure

### Drift Detection (`.github/workflows/drift-detection.yml`)

- **Schedule**: Daily at 6 AM UTC (cron: `0 6 * * *`)
- **Manual Trigger**: Workflow dispatch with environment selection (staging, production, or all)
- **Purpose**: Detect infrastructure drift using `terraform plan -detailed-exitcode`
- **Matrix Strategy**: Runs for both environments in parallel (fail-fast disabled)
- **Output**: Plan output saved as artifact (retained 7 days)
- **Notification**: Slack alerts when drift is detected (exit code 2)

### Security Scanning (`.github/workflows/security-scan.yml`)

- **Trigger**: On PR and push to main (for `terraform/**` changes)
- **Tools**:
  - `tfsec` - Terraform security scanner (aquasecurity/tfsec-action@v1.0.3)
  - `checkov` - Policy-as-code scanner (bridgecrewio/checkov-action@v12)
  - `trivy` - IaC vulnerability scanner (aquasecurity/trivy-action, severity: CRITICAL, HIGH, MEDIUM)
- **Purpose**: Catch security misconfigurations
- **Output**: SARIF reports uploaded to GitHub Security tab (all tools run with soft_fail enabled)

## Common Operations

### Deploying a New Service Version

1. Update container image tag in Terraform
2. Run `terraform apply`
3. ECS performs rolling deployment

Or via AWS CLI:

```bash
aws ecs update-service \
  --cluster goodloan-staging-ecs-cluster \
  --service goodloan-staging-backend \
  --force-new-deployment
```

### Scaling Services

```bash
# Scale to 3 instances
aws ecs update-service \
  --cluster goodloan-staging-ecs-cluster \
  --service goodloan-staging-backend \
  --desired-count 3
```

### Viewing Service Status

```bash
aws ecs describe-services \
  --cluster goodloan-staging-ecs-cluster \
  --services goodloan-staging-backend \
  --query 'services[0].{name:serviceName,status:status,running:runningCount,desired:desiredCount}'
```

### Checking Deployment Status

```bash
aws ecs describe-services \
  --cluster goodloan-staging-ecs-cluster \
  --services goodloan-staging-backend \
  --query 'services[0].deployments[*].{status:status,running:runningCount,rollout:rolloutState}'
```

### Restarting a Service

```bash
aws ecs update-service \
  --cluster goodloan-staging-ecs-cluster \
  --service goodloan-staging-backend \
  --force-new-deployment
```

### Viewing Recent Events

```bash
aws ecs describe-services \
  --cluster goodloan-staging-ecs-cluster \
  --services goodloan-staging-backend \
  --query 'services[0].events[0:5].[createdAt,message]'
```

## Bastion Operations

### SSH to Bastion

```bash
# Get SSH key
aws secretsmanager get-secret-value \
  --secret-id staging/bastion-pk \
  --query 'SecretString' \
  --output text > /tmp/bastion-key.pem
chmod 600 /tmp/bastion-key.pem

# SSH
ssh -i /tmp/bastion-key.pem ec2-user@staging-bastion.gdln-app.com
```

### Verify VPN Status

```bash
ssh -i /tmp/bastion-key.pem ec2-user@staging-bastion.gdln-app.com \
  "sudo ipsec verify && sudo systemctl status xl2tpd --no-pager"
```

### Restart VPN Services

```bash
ssh -i /tmp/bastion-key.pem ec2-user@staging-bastion.gdln-app.com \
  "sudo systemctl restart ipsec && sudo systemctl restart xl2tpd"
```

## Monitoring Commands

### CloudWatch Logs

```bash
# Tail logs
aws logs tail /aws/ecs/goodloan-staging --follow

# Search logs
aws logs filter-log-events \
  --log-group-name /aws/ecs/goodloan-staging \
  --filter-pattern "ERROR"
```

### RDS Metrics

```bash
# macOS (BSD date)
aws cloudwatch get-metric-statistics \
  --namespace AWS/RDS \
  --metric-name CPUUtilization \
  --dimensions Name=DBInstanceIdentifier,Value=goodloan-staging-rds-auth \
  --start-time $(date -u -v-1H +%Y-%m-%dT%H:%M:%SZ) \
  --end-time $(date -u +%Y-%m-%dT%H:%M:%SZ) \
  --period 300 \
  --statistics Average

# Linux (GNU date)
aws cloudwatch get-metric-statistics \
  --namespace AWS/RDS \
  --metric-name CPUUtilization \
  --dimensions Name=DBInstanceIdentifier,Value=goodloan-staging-rds-auth \
  --start-time $(date -u -d '1 hour ago' +%Y-%m-%dT%H:%M:%SZ) \
  --end-time $(date -u +%Y-%m-%dT%H:%M:%SZ) \
  --period 300 \
  --statistics Average
```

## Disaster Recovery

### Database Restore

```bash
# List snapshots
aws rds describe-db-snapshots \
  --db-instance-identifier goodloan-staging-rds-auth

# Restore from snapshot
aws rds restore-db-instance-from-db-snapshot \
  --db-instance-identifier goodloan-staging-rds-auth-restored \
  --db-snapshot-identifier snapshot-name
```

### Recreate Bastion

If bastion is corrupted, Terraform will recreate it:

```bash
# Using terraform apply -replace (recommended, terraform taint is deprecated)
terraform apply -replace="module.bastion[0].aws_instance.bastion"
```

Note: This changes the bastion IP and requires VPN reconfiguration.
