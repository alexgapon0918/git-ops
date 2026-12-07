# EXSTNGIMPL-161 Phase 1.6: Break-Glass IAM Role
# Emergency access role with AdminAccess, protected by MFA.
# Must exist BEFORE Phase 5 revokes AdministratorAccess from users.
#
# To apply: Add to git-ops/terraform/shared/ and run via Atlantis PR
# NOTE: Uses data.aws_caller_identity.current from main.tf (not redeclared here)

resource "aws_iam_role" "break_glass" {
  name = "goodloan-break-glass"
  path = "/emergency/"

  # Only assumable by IAM users in this account WITH MFA
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"
        }
        Action = "sts:AssumeRole"
        Condition = {
          Bool = {
            "aws:MultiFactorAuthPresent" = "true"
          }
        }
      }
    ]
  })

  max_session_duration = 3600 # 1 hour max (force re-auth for extended work)

  tags = {
    Name        = "goodloan-break-glass"
    ManagedBy   = "terraform"
    Purpose     = "Emergency admin access with MFA requirement"
    Ticket      = "EXSTNGIMPL-161"
    Environment = "shared"
  }
}

resource "aws_iam_role_policy_attachment" "break_glass_admin" {
  role       = aws_iam_role.break_glass.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

output "break_glass_role_arn" {
  value       = aws_iam_role.break_glass.arn
  description = "Break-glass role ARN — use via 'aws sts assume-role' with MFA during incidents"
}
