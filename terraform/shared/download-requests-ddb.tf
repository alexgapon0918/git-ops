# EXSTNGIMPL-43: DynamoDB audit table for "Download Your Success Package" popup.
#
# What this is
# ------------
# The legacy `downloadRequest` Lambda (Amplify-named -dev / -test) currently only
# fans out the popup submission to SNS. EXSTNGIMPL-43 promised a per-submission
# audit trail in DynamoDB so sales never loses a record if email delivery fails
# and so we keep the canonical `cognito_username` (per EXSTNGIMPL-201) alongside
# the rest of the form payload.
#
# Schema (matches the public commitment in EXSTNGIMPL-43 Jira comment 16465):
#   PK  user_id      (S)   — Cognito username when known, else generated id
#   SK  request_ts   (S)   — ISO 8601 UTC, naturally sortable for time queries
#   Other attributes (written by the writer, not part of the key schema):
#     email, phone_number, cognito_username, given_name, family_name,
#     client_ip, consent
#
# Why DynamoDB and not RDS
# ------------------------
# The legacy Lambda is stateless and runs outside any VPC. Adding RDS access
# would drag it into VPC/SG land mid-EXSTNGIMPL-161 (where this exact Lambda is
# being imported into Terraform). DynamoDB only needs a single IAM policy on the
# existing Lambda role. The new ECS-based backend (production) uses the same
# table to keep the on-disk audit format identical across stacks.
#
# Scope (3 envs)
# --------------
# Naming maps to the three real environments:
#
#   env key      table name                              binding
#   ──────────   ─────────────────────────────────────   ───────────────────────
#   dev          goodloan-download-requests-dev          legacy `downloadRequest-dev`
#                                                        Lambda role (real prod
#                                                        traffic on goodloan.ai
#                                                        today — Amplify named
#                                                        the only deployed
#                                                        environment "-dev")
#   staging      goodloan-download-requests-staging      none (forward-looking;
#                                                        new ECS staging stack
#                                                        does not yet have a
#                                                        download-request handler
#                                                        — Lambda code follow-up)
#   production   goodloan-download-requests-production   IAM **policy** present
#                                                        but unattached: the
#                                                        `goodloan-production-
#                                                        ecs-task` role does not
#                                                        exist yet (production
#                                                        ECS cluster not deployed
#                                                        — see terraform/
#                                                        production/main.tf,
#                                                        zero ecs_cluster state).
#                                                        Attachment ships in the
#                                                        same PR that brings up
#                                                        production ECS.
#
# The legacy `-test` Lambda role exists
# (`goodloanaiwebappappLambdaRole6898d74c-test`) but is intentionally NOT bound
# to the staging table — staging is the forward-looking ECS stack, not the
# legacy Amplify "-test" environment. That binding (if ever wanted) is out of
# scope.
#
# Deletion protection
# -------------------
# `dev` (which IS production traffic on the legacy stack) and `production` get
# `deletion_protection_enabled = true`. Audit records are write-once and
# expensive to lose. `staging` left unprotected so the table can be torn down
# with a normal `terraform destroy` if the schema needs to change before any
# real writer ships.

locals {
  download_requests_envs = {
    dev = {
      deletion_protection = true # legacy stack handles real prod traffic
    }
    staging = {
      deletion_protection = false # forward-looking, no writer yet
    }
    production = {
      deletion_protection = true # new ECS stack target
    }
  }
}

# ─── DynamoDB tables ─────────────────────────────────────────────────────────

resource "aws_dynamodb_table" "download_requests" {
  for_each = local.download_requests_envs

  name                        = "goodloan-download-requests-${each.key}"
  billing_mode                = "PAY_PER_REQUEST"
  hash_key                    = "user_id"
  range_key                   = "request_ts"
  deletion_protection_enabled = each.value.deletion_protection

  attribute {
    name = "user_id"
    type = "S"
  }

  attribute {
    name = "request_ts"
    type = "S"
  }

  point_in_time_recovery {
    enabled = true
  }

  server_side_encryption {
    enabled = true
  }

  tags = {
    Name        = "goodloan-download-requests-${each.key}"
    Environment = each.key
    ManagedBy   = "terraform"
    Ticket      = "EXSTNGIMPL-43"
    Service     = each.key == "production" ? "backend-ecs" : "downloadRequest-lambda"
  }
}

# ─── IAM: write-only access for the legacy `downloadRequest-dev` Lambda ──────
# Lookup the existing role (created outside Terraform by Amplify) so the
# attachment works whether or not the role is ever imported into TF.
# Reminder: in the legacy Amplify naming, `-dev` IS the Lambda serving real prod
# traffic on goodloan.ai today.

data "aws_iam_role" "download_request_lambda_dev" {
  name = "goodloanaiwebappappLambdaRole6898d74c-dev"
}

resource "aws_iam_policy" "download_requests_write_dev" {
  name        = "goodloan-download-requests-write-dev"
  description = "EXSTNGIMPL-43: PutItem on download-requests audit table for downloadRequest-dev Lambda"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "DownloadRequestsPutItem"
        Effect   = "Allow"
        Action   = ["dynamodb:PutItem"]
        Resource = aws_dynamodb_table.download_requests["dev"].arn
      }
    ]
  })

  tags = {
    ManagedBy = "terraform"
    Ticket    = "EXSTNGIMPL-43"
  }
}

resource "aws_iam_role_policy_attachment" "download_requests_write_dev" {
  role       = data.aws_iam_role.download_request_lambda_dev.name
  policy_arn = aws_iam_policy.download_requests_write_dev.arn
}

# ─── IAM: production policy (unattached — see header comment) ────────────────
# We create the policy now so:
#   1. It's visible in IAM console / AWS Config / SCP audits with the same
#      naming convention as -dev, not a silent no-op.
#   2. The follow-up PR that ships `module.ecs_cluster` for production is a
#      single 4-line `aws_iam_role_policy_attachment` against a known ARN
#      (exposed via output below) — no schema decisions to re-litigate.
#   3. If production ECS ships before this policy is wired up, plan/apply on
#      that PR will surface the missing attachment loudly (the policy is right
#      there; not attaching it is an obvious omission).
# We do NOT create the attachment here because `goodloan-production-ecs-task`
# does not exist yet (terraform/production has no ecs_cluster module deployed —
# verified via `terraform state list` 2026-05-06: 19 resources, zero ECS).

resource "aws_iam_policy" "download_requests_write_production" {
  name        = "goodloan-download-requests-write-production"
  description = "EXSTNGIMPL-43: PutItem on download-requests audit table for the new ECS backend (production). Attach to goodloan-production-ecs-task once production ECS is deployed."

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "DownloadRequestsPutItem"
        Effect   = "Allow"
        Action   = ["dynamodb:PutItem"]
        Resource = aws_dynamodb_table.download_requests["production"].arn
      }
    ]
  })

  tags = {
    ManagedBy = "terraform"
    Ticket    = "EXSTNGIMPL-43"
  }
}

# ─── Outputs ─────────────────────────────────────────────────────────────────

output "download_requests_table_arns" {
  description = "DynamoDB table ARNs for download-request audit storage, keyed by env"
  value       = { for env, t in aws_dynamodb_table.download_requests : env => t.arn }
}

output "download_requests_table_names" {
  description = "DynamoDB table names for download-request audit storage, keyed by env"
  value       = { for env, t in aws_dynamodb_table.download_requests : env => t.name }
}

output "download_requests_write_production_policy_arn" {
  description = "ARN of the unattached PutItem policy for production. Attach to the production ECS task role once it exists."
  value       = aws_iam_policy.download_requests_write_production.arn
}
