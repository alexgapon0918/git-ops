# Git-Ops Infrastructure

## Rules

- **Always use Makefile targets** for AWS operations — never raw `aws` CLI commands
- `AWS_PROFILE=gdln-wr` for all AWS CLI commands

## Makefile (`make help` for full list)

| Target | Usage |
|--------|-------|
| `backend-build-deploy` | Build, push, deploy backend |
| `calc-build-deploy` | Build, push, deploy calculations |
| `backend-migrate` | Run Django migrations (for_auth DB) |
| `backend-shell CMD="..."` | Run management command |
| `seed-staging` | Seed users + financial_status tables |
| `backend-create-user` | Create e2e_admin superuser + OTP tokens |
| `task-status TASK_ID=x` | Check ECS task status |
| `task-logs TASK_ID=x` | Get CloudWatch logs for task |
| `opensearch-query PATH="..."` | Query OpenSearch from VPC |
| `opensearch-setup` | Create OpenSearch Dashboards index patterns |
| `opensearch-ism-setup` | Apply 30-day ISM retention policy |
| `prom-query QUERY="..."` | Query Prometheus metrics |
| `prom-labels` | List all Prometheus metric names |
| `vpn-creds` | Show VPN secrets |
| `tf-plan [TARGET=module.x]` | Terraform plan |
| `tf-apply [TARGET=module.x]` | Terraform apply |
| `sso-check` | Check IAM Identity Center status |

## Staging URLs

| Service | URL |
|---------|-----|
| Frontend | `https://staging-app.gdln-app.com` |
| Backend API | `https://staging-api-v2.gdln-app.com` |
| OTEL Collector | `https://staging-otel.gdln-app.com` |
| OpenSearch | VPN required: `vpc-goodloan-staging-logs-.../_dashboards/` |

## Internal Service Discovery (VPC)

`backend.staging.local:8000` · `calculations.staging.local:8080` · `otel-collector.staging.local:4317` (gRPC) / `:4318` (HTTP)

## VPN (L2TP/IPSec)

- Bastion: `staging-bastion.gdln-app.com` (`54.90.194.35`)
- Client CIDR: `10.0.5.0/24`, VPC DNS: `10.1.0.2`
- iptables RETURN rule preserves client IPs (no masquerade to VPC)
- Required for: OpenSearch, Grafana, RDS

## ECS Cluster

- Cluster: `goodloan-staging-ecs-cluster`
- Services: `goodloan-staging-backend`, `goodloan-staging-calculations`, `goodloan-staging-otel-collector`
- ECR: `goodloan-backend`, `goodloan-calculations`
- Image tags: `terraform/staging/versions.json`

## Backend

- Dual DB: `default` (sales) + `for_auth` (auth) with `AuthRouter`
- `using('for_auth')` required for auth model queries in management commands
- `users` + `financial_status` tables are `managed=False` — created by `seed_staging_data` command, not migrations
- Static OTP tokens for 2FA testing: `e2etoken00`-`e2etoken19`
- `CSRF_TRUSTED_ORIGINS` configurable via env var in terraform

## Calculations Service

- Flask 3.0.3, port 8080, internal-only (no ALB)
- OTEL instrumented via `opentelemetry-instrumentation-flask`
- `enable_otel=true` in terraform ecs-service module (auto-adds OTEL env vars, service name: `goodloan-calculations`)

## OTEL Collector

- v0.144.0 contrib, config: `modules/observability/otel-config.yaml`
- Processors: `filter/healthcheck` (drops `/health/` spans) → `batch`
- OpenSearch exporter ss4o mode — exporter is unmaintained, ss4o traces can't be visualized in Trace Analytics
- Django instrumentation uses old semconv: `http.target` not `url.path`
- 404/500 logs from `django.request` logger lack trace correlation (`otelTraceID: "0"`) — upstream limitation of `opentelemetry-instrumentation-django` (`log_response()` fires outside active span context). Application-level logs and trace spans have correct trace IDs.

## Grafana

- Self-hosted Grafana 11.4.0 on ECS Fargate (not AWS Managed Grafana)
- VPN-only access: `grafana.staging.local:3000`
- Anonymous auth enabled (Admin role) — no login required
- Prometheus datasource provisioned via entrypoint (SigV4 auth)
- Dashboard and alerting provisioned via `/etc/grafana/provisioning/`

## Frontend

- Angular 21 + Cognito auth + OTEL browser instrumentation
- AWS Amplify `signIn()` resolves outside NgZone — must wrap state mutations in `ngZone.run()`
- Sidebar step completion uses hardcoded route arrays — `/settings` and `/dashboard` added as non-flow pages
- Deployed via S3 + CloudFront (`frontend-cdn` module)

## Test Accounts

| App | Username | Password |
|-----|----------|----------|
| Frontend (Cognito) | `e2e-test@gdln-app.com` | `TestPassword14ch@` |
| Backend (Django) | `e2e_admin` | `E2eAdmin@14chars!!` |

## Backend 2FA

```python
import pyotp, base64
hex_key = '<key_from_db>'  # from auth DB otp_totp_totpdevice table
totp = pyotp.TOTP(base64.b32encode(bytes.fromhex(hex_key)).decode())
print(totp.now())
```

## Terraform Version

- **Minimum version:** 1.14.x (`required_version = "~> 1.14.0"` in all versions.tf)
- **CI pinned to:** 1.14.6
- Local dev must use 1.14.x — run `terraform version` to verify
- State format was upgraded from 1.5.0 → 1.14.6 — downgrading is not supported
- Backend configs emit a deprecation warning for `dynamodb_table` (replaced by `use_lockfile` in TF 1.11+) — cosmetic, no action needed

## Secrets (AWS Secrets Manager)

`staging/rds-password` · `staging/django-secret-key` · `staging/vpn-pass` · `staging/vpn-ipsec-secret`
