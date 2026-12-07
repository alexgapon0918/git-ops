# =============================================================================
# IAM Policy: george-admin (INACTIVE -- Deactivation Candidate)
# =============================================================================
# Based on 90-day CloudTrail analysis (EXSTNGIMPL-161)
# ZERO events in the last 90 days. No API or console activity detected.
#
# RECOMMENDATION: Deactivate this account immediately.
#   1. Disable all access keys
#   2. Disable console access (remove password)
#   3. Attach this minimal policy as a placeholder during review period
#   4. If no objection after 30 days, delete the IAM user entirely
#
# This policy grants ONLY self-service IAM (password change, identity check)
# so the user can re-authenticate if reactivation is needed, but cannot
# access any AWS services.
# =============================================================================

resource "aws_iam_policy" "user_george_admin_scoped" {
  name        = "goodloan-george-admin-scoped"
  description = "Minimal placeholder policy for george-admin -- ZERO CloudTrail events in 90 days, pending deactivation (EXSTNGIMPL-161)"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [

      # ----- Self-service IAM only (always included) -----
      # This is the absolute minimum. No service access granted.
      {
        Sid    = "IAMSelfService"
        Effect = "Allow"
        Action = [
          "iam:ChangePassword",
          "iam:GetUser",
          "iam:GetLoginProfile",
          "iam:ListMFADevices"
        ]
        Resource = "arn:aws:iam::*:user/$${aws:username}"
      },

      # ----- STS: identity check only -----
      {
        Sid    = "STSIdentity"
        Effect = "Allow"
        Action = [
          "sts:GetCallerIdentity"
        ]
        Resource = "*"
      }

      # No service-level permissions granted.
      # This account had ZERO activity in 90 days and should be deactivated.
    ]
  })

  tags = {
    ManagedBy        = "terraform"
    Ticket           = "EXSTNGIMPL-161"
    DeactivationNote = "Zero CloudTrail events in 90 days. Pending deactivation review."
  }
}
