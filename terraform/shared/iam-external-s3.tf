# IAM user and policies for external partner S3 bucket access
# Partner accesses bulk-generation-goodloan bucket via direct console URL only
# SOC2 controls: least privilege, strong password policy, no programmatic access, defense-in-depth deny, audit tags

# TODO: Enable CloudTrail S3 data events for bulk-generation-goodloan bucket
# TODO: Consider adding IP restriction via Condition on the allow policy

# Account-level password policy (applies to all IAM users)
resource "aws_iam_account_password_policy" "strict" {
  minimum_password_length        = 14
  require_lowercase_characters   = true
  require_uppercase_characters   = true
  require_numbers                = true
  require_symbols                = true
  allow_users_to_change_password = true
}

# IAM user for external partner
resource "aws_iam_user" "external_partner_bulk" {
  name = "external-partner-bulk"
  path = "/external/"

  tags = {
    Purpose          = "External partner read-only access to bulk-generation-goodloan S3 bucket"
    ExternalAccess   = "true"
    ExpirationReview = "2026-08-16"
  }
}

# Console login profile (password reset required on first login)
resource "aws_iam_user_login_profile" "external_partner_bulk" {
  user                    = aws_iam_user.external_partner_bulk.name
  password_reset_required = true

  lifecycle {
    ignore_changes = [password_reset_required, password_length]
  }
}

# Store credentials in Secrets Manager for secure retrieval and transmission
resource "aws_secretsmanager_secret" "external_partner_bulk_credentials" {
  name                    = "goodloan/external-partner-bulk-credentials"
  description             = "Console credentials for external partner S3 access"
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "external_partner_bulk_credentials" {
  secret_id = aws_secretsmanager_secret.external_partner_bulk_credentials.id
  secret_string = jsonencode({
    iam_username      = aws_iam_user.external_partner_bulk.name
    console_password  = aws_iam_user_login_profile.external_partner_bulk.password
    console_url       = "https://${data.aws_caller_identity.current.account_id}.signin.aws.amazon.com/console"
    bucket_direct_url = "https://us-east-1.console.aws.amazon.com/s3/buckets/bulk-generation-goodloan?region=us-east-1&tab=objects"
  })
}

# Policy: S3 read-only access to bulk-generation-goodloan (direct URL only, no ListAllMyBuckets)
resource "aws_iam_user_policy" "external_partner_bulk_s3_readonly" {
  name = "s3-bulk-generation-readonly"
  user = aws_iam_user.external_partner_bulk.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowBucketLocation"
        Effect = "Allow"
        Action = [
          "s3:GetBucketLocation"
        ]
        Resource = "arn:aws:s3:::bulk-generation-goodloan"
      },
      {
        Sid    = "AllowListBucket"
        Effect = "Allow"
        Action = [
          "s3:ListBucket"
        ]
        Resource = "arn:aws:s3:::bulk-generation-goodloan"
      },
      {
        Sid    = "AllowGetObjects"
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:GetObjectVersion"
        ]
        Resource = "arn:aws:s3:::bulk-generation-goodloan/*"
      }
    ]
  })
}

# Policy: Deny all other AWS services (defense-in-depth)
# Managed policy (not inline) to avoid the 2048-byte inline policy size limit.
# NotAction exempts only the specific S3 read actions and IAM/STS self-service.
# s3:ListAllMyBuckets is NOT exempted — explicitly denied by this policy.
# IAM self-service read-only actions are exempted to allow the Console Security
# Credentials page to render for password management. These remain implicitDeny
# (no Allow policy grants them). No security risk: user has no access keys,
# SSH keys, or signing certs.
resource "aws_iam_policy" "external_partner_bulk_deny_other_services" {
  name        = "external-partner-bulk-deny-other-services"
  path        = "/external/"
  description = "Deny all AWS services except S3 read and IAM self-service for external partner"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "DenyEverythingExceptAllowed"
        Effect = "Deny"
        NotAction = [
          "s3:ListBucket",
          "s3:GetBucketLocation",
          "s3:GetObject",
          "s3:GetObjectVersion",
          "iam:ChangePassword",
          "iam:GetAccountPasswordPolicy",
          "iam:GetUser",
          "iam:ListAccessKeys",
          "iam:GetAccessKeyLastUsed",
          "iam:ListSSHPublicKeys",
          "iam:GetSSHPublicKey",
          "iam:ListSigningCertificates",
          "iam:ListServiceSpecificCredentials",
          "sts:GetCallerIdentity"
        ]
        Resource = "*"
      }
    ]
  })
}

resource "aws_iam_user_policy_attachment" "external_partner_bulk_deny_other_services" {
  user       = aws_iam_user.external_partner_bulk.name
  policy_arn = aws_iam_policy.external_partner_bulk_deny_other_services.arn
}

# Outputs
output "external_partner_bulk_user_arn" {
  description = "ARN of the external partner IAM user"
  value       = aws_iam_user.external_partner_bulk.arn
}

output "external_partner_bulk_credentials_secret_arn" {
  description = "ARN of the Secrets Manager secret containing external partner credentials"
  value       = aws_secretsmanager_secret.external_partner_bulk_credentials.arn
}
