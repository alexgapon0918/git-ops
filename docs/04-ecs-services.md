# ECS Services

## Cluster Configuration

| Environment | Cluster Name                       | Capacity Providers     |
|-------------|------------------------------------|------------------------|
| Staging     | `goodloan-staging-ecs-cluster`     | FARGATE, FARGATE_SPOT  |
| Production  | `goodloan-production-ecs-cluster`  | FARGATE, FARGATE_SPOT  |

**Features:**

- Container Insights enabled for monitoring
- ECS Exec enabled for debugging (SSM Session Manager)
- Default capacity provider strategy uses FARGATE with base of 1

## Services

### Backend Service

| Setting              | Staging                      | Production                      |
|----------------------|------------------------------|---------------------------------|
| **Service Name**     | `goodloan-staging-backend`   | `goodloan-production-backend`   |
| **Container Port**   | 8000                         | 8000                            |
| **CPU**              | 512                          | 1024                            |
| **Memory**           | 1024                         | 2048                            |
| **Desired Count**    | 1                            | 2                               |
| **Auto Scaling**     | Disabled                     | 2-6 tasks                       |
| **Service Discovery**| `backend.staging.local`      | `backend.production.local`      |

### Calculations Service

| Setting              | Staging                           | Production                           |
|----------------------|-----------------------------------|--------------------------------------|
| **Service Name**     | `goodloan-staging-calculations`   | `goodloan-production-calculations`   |
| **Container Port**   | 8080                              | 8080                                 |
| **CPU**              | 256                               | 512                                  |
| **Memory**           | 512                               | 1024                                 |
| **Desired Count**    | 1                                 | 2                                    |
| **Auto Scaling**     | Disabled                          | 2-4 tasks                            |
| **Internal Only**    | Yes                               | Yes                                  |
| **Service Discovery**| `calculations.staging.local`      | `calculations.production.local`      |

### OTEL Collector

Deployed via the observability module when `enable_observability = true`. Receives traces and metrics from application services via OTLP protocol.

| Setting              | Staging                           | Production                           |
|----------------------|-----------------------------------|--------------------------------------|
| **Service Name**     | `goodloan-staging-otel-collector` | `goodloan-production-otel-collector` |
| **CPU**              | 256                               | 256                                  |
| **Memory**           | 512                               | 512                                  |
| **Ports**            | 4317 (gRPC), 4318 (HTTP)          | 4317 (gRPC), 4318 (HTTP)             |
| **Service Discovery**| `otel-collector.staging.local`    | `otel-collector.production.local`    |

**Connecting Services to OTEL:**

To enable tracing for an ECS service, set `enable_otel = true` and provide the collector endpoint:

```hcl
module "backend" {
  # ... other config ...
  enable_otel             = true
  otel_collector_endpoint = "otel-collector.staging.local"
}
```

This automatically injects OTEL environment variables into the container:

- `OTEL_SERVICE_NAME`
- `OTEL_EXPORTER_OTLP_ENDPOINT`
- `OTEL_TRACES_EXPORTER`
- `OTEL_METRICS_EXPORTER`

## Application Load Balancer

| Environment | DNS Name                                                | Listeners                                  |
|-------------|--------------------------------------------------------|---------------------------------------------|
| Staging     | `goodloan-staging-alb-*.us-east-1.elb.amazonaws.com`    | HTTP (80) -> HTTPS redirect, HTTPS (443)   |
| Production  | `goodloan-production-alb-*.us-east-1.elb.amazonaws.com` | HTTP (80) -> HTTPS redirect, HTTPS (443)   |

**Security:**

- TLS 1.3 policy: `ELBSecurityPolicy-TLS13-1-2-2021-06`
- Production ALB has deletion protection enabled

### Routing Rules

Routing uses **host header** matching (not path-based):

| Host Header                   | Target                      |
|-------------------------------|-----------------------------|
| `staging-api-v2.gdln-app.com` | Backend service (staging)   |
| `api-v2.gdln-app.com`         | Backend service (production)|

Health checks on `/health/`

## Deployment

Services use ECS rolling deployment with circuit breaker:

```hcl
deployment_circuit_breaker {
  enable   = true
  rollback = true
}
```

## Logs

All services log to CloudWatch:

| Environment | Log Group                      |
|-------------|--------------------------------|
| Staging     | `/aws/ecs/goodloan-staging`    |
| Production  | `/aws/ecs/goodloan-production` |

Log streams are prefixed with the service name (e.g., `backend/`, `calculations/`).

### Viewing Logs

```bash
# Stream backend logs
aws logs tail /aws/ecs/goodloan-staging --follow --filter-pattern "backend"

# Get recent calculation service logs
aws logs filter-log-events \
  --log-group-name /aws/ecs/goodloan-staging \
  --log-stream-name-prefix calculations \
  --start-time $(date -v-1H +%s000)
```

## Scaling

### Manual Scaling

To scale a service manually:

```bash
aws ecs update-service \
  --cluster goodloan-staging-ecs-cluster \
  --service goodloan-staging-backend \
  --desired-count 2
```

Or update `desired_count` in Terraform and apply.

### Auto Scaling (Production)

Production services have auto scaling enabled with CPU-based target tracking:

| Service      | Min | Max | Target CPU |
|--------------|-----|-----|------------|
| Backend      | 2   | 6   | 70%        |
| Calculations | 2   | 4   | 70%        |

Scale-out cooldown: 60 seconds
Scale-in cooldown: 300 seconds

## Debugging with ECS Exec

ECS Exec is enabled for all services. To connect to a running container:

```bash
aws ecs execute-command \
  --cluster goodloan-staging-ecs-cluster \
  --task <task-id> \
  --container backend \
  --interactive \
  --command "/bin/sh"
```
