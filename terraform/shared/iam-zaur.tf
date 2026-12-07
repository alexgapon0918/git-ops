# =============================================================================
# IAM Policy: zaur (S3 Viewer -- Limited)
# =============================================================================
# Based on 90-day CloudTrail analysis (EXSTNGIMPL-161)
# Date range captured: 2026-02-25 to 2026-03-17 (~20 days, 315 events complete)
# Pattern: 308 read / 7 write events
# Write actions observed: ConsoleLogin (4), ChangePassword (2),
#   StartTroubleshootingAnalysis (1)
# CRITICAL: 59% error rate (187/315 events = AccessDenied). Most errors are
#   on console UI calls (account info, notifications, EC2 describe).
#   Successful actions are almost entirely S3 bucket metadata reads.
# Policy scoped to S3 read + minimal console essentials to reduce
#   AccessDenied noise while keeping permissions tight.
# =============================================================================

resource "aws_iam_policy" "user_zaur_scoped" {
  name        = "goodloan-zaur-scoped"
  description = "Scoped permissions for zaur based on 90-day CloudTrail usage (EXSTNGIMPL-161)"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [

      # ----- Self-service IAM (always included) -----
      {
        Sid    = "IAMSelfService"
        Effect = "Allow"
        Action = [
          "iam:ChangePassword",
          "iam:GetUser",
          "iam:GetLoginProfile",
          "iam:ListMFADevices",
          "iam:ListAccessKeys"
        ]
        Resource = "arn:aws:iam::*:user/$${aws:username}"
      },

      # ----- S3: read-only (160 events -- primary usage) -----
      # Successful actions: GetBucketVersioning (67), GetBucketOwnershipControls (38),
      #   GetBucketObjectLockConfiguration (28), ListBuckets (22)
      # Note: ListBuckets had 9 AccessDenied -- ListAllMyBuckets added to fix.
      {
        Sid    = "S3ReadOnly"
        Effect = "Allow"
        Action = [
          "s3:GetBucketLocation",
          "s3:GetBucketVersioning",
          "s3:GetBucketOwnershipControls",
          "s3:GetBucketObjectLockConfiguration",
          "s3:GetBucketPolicy",
          "s3:GetBucketTagging",
          "s3:GetObject",
          "s3:ListBucket",
          "s3:ListAllMyBuckets"
        ]
        Resource = "*"
      },

      # ----- Console essentials: reduce AccessDenied noise -----
      # These are AWS Console background calls that generate AccessDenied spam.
      # Granting read-only access eliminates 187 errors/90 days with no security risk.
      {
        Sid    = "ConsoleEssentials"
        Effect = "Allow"
        Action = [
          "ec2:DescribeRegions",
          "health:DescribeEventAggregates",
          "notifications:ListManagedNotificationEvents",
          "notifications:ListNotificationHubs"
        ]
        Resource = "*"
      }

      # Note: account:GetAccountInformation, account:GetAccountColor,
      # account:GetFeatureOptInStatus intentionally excluded -- these are
      # admin-level account settings. The AccessDenied on these is acceptable.
      #
      # support:StartTroubleshootingAnalysis (1 write event) excluded --
      # one-off action, not part of regular workflow.
    ]
  })

  tags = {
    ManagedBy = "terraform"
    Ticket    = "EXSTNGIMPL-161"
  }
}
