# =============================================================================
# IAM Policy: jane (Read-Only Console Viewer)
# =============================================================================
# Based on 90-day CloudTrail analysis (EXSTNGIMPL-161)
# Date range captured: 2026-03-23 to 2026-03-28 (~5 days, 1000 events capped)
# Pattern: 1,000 read / 0 write events -- 100% read-only
# No write actions observed. Strictly read-only policy.
# Note: AccessDenied on ce:GetCostAndUsage (6) and ce:GetCostForecast (3) --
#   Cost Explorer access intentionally excluded. Add if business need arises.
# =============================================================================

resource "aws_iam_policy" "user_jane_scoped" {
  name        = "goodloan-jane-scoped"
  description = "Scoped permissions for jane based on 90-day CloudTrail usage (EXSTNGIMPL-161)"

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

      # ----- CloudWatch Logs: read-only (136 events -- DescribeMetricFilters) -----
      # Primary usage: viewing log metric filters in the console.
      {
        Sid    = "CloudWatchLogsReadOnly"
        Effect = "Allow"
        Action = [
          "cloudwatch:DescribeAlarms",
          "cloudwatch:GetMetricData",
          "cloudwatch:GetMetricStatistics",
          "cloudwatch:ListMetrics",
          "cloudwatch:GetDashboard",
          "cloudwatch:ListDashboards",
          "logs:DescribeMetricFilters",
          "logs:DescribeLogGroups",
          "logs:DescribeLogStreams",
          "logs:FilterLogEvents",
          "logs:GetLogEvents"
        ]
        Resource = "*"
      },

      # ----- CloudFront: read-only (42 events -- GetDistribution, etc.) -----
      {
        Sid    = "CloudFrontReadOnly"
        Effect = "Allow"
        Action = [
          "cloudfront:GetDistribution",
          "cloudfront:GetDistributionConfig",
          "cloudfront:ListDistributions",
          "cloudfront:ListInvalidations",
          "cloudfront:GetInvalidation"
        ]
        Resource = "*"
      },

      # ----- S3: read-only (33 events -- bucket metadata inspection) -----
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
          "s3:ListBucket",
          "s3:ListAllMyBuckets"
        ]
        Resource = "*"
      },

      # ----- Route53: read-only (9 events -- ListHostedZonesByName) -----
      {
        Sid    = "Route53ReadOnly"
        Effect = "Allow"
        Action = [
          "route53:ListHostedZones",
          "route53:ListHostedZonesByName",
          "route53:GetHostedZone",
          "route53:ListResourceRecordSets"
        ]
        Resource = "*"
      },

      # ----- ACM: read-only (9 events -- certificate inspection) -----
      {
        Sid    = "ACMReadOnly"
        Effect = "Allow"
        Action = [
          "acm:DescribeCertificate",
          "acm:ListCertificates",
          "acm:GetCertificate",
          "acm:ListTagsForCertificate"
        ]
        Resource = "*"
      },

      # ----- WAF/WAFv2: read-only (5 events -- viewing WAF configs) -----
      {
        Sid    = "WAFReadOnly"
        Effect = "Allow"
        Action = [
          "wafv2:GetWebACL",
          "wafv2:GetWebACLForResource",
          "wafv2:ListWebACLs",
          "wafv2:ListRuleGroups",
          "wafv2:GetRuleGroup",
          "waf:GetWebACL",
          "waf:ListWebACLs"
        ]
        Resource = "*"
      },

      # ----- EC2: read-only (6 events -- limited console browsing) -----
      {
        Sid    = "EC2ReadOnly"
        Effect = "Allow"
        Action = [
          "ec2:DescribeRegions",
          "ec2:DescribeInstances",
          "ec2:DescribeSecurityGroups",
          "ec2:DescribeVpcs"
        ]
        Resource = "*"
      },

      # ----- Shield: read-only (2 events -- DDoS protection status) -----
      {
        Sid    = "ShieldReadOnly"
        Effect = "Allow"
        Action = [
          "shield:GetSubscriptionState",
          "shield:DescribeProtection"
        ]
        Resource = "*"
      },

      # ----- Internet Monitor: read-only (2 events) -----
      {
        Sid    = "InternetMonitorReadOnly"
        Effect = "Allow"
        Action = [
          "internetmonitor:ListMonitors",
          "internetmonitor:GetMonitor"
        ]
        Resource = "*"
      },

      # ----- KMS: Decrypt for console operations -----
      {
        Sid    = "KMSDecrypt"
        Effect = "Allow"
        Action = [
          "kms:Decrypt",
          "kms:DescribeKey"
        ]
        Resource = "*"
      }

      # Note: No write permissions granted. jane is 100% read-only.
      # Cost Explorer (ce:*) intentionally excluded -- AccessDenied observed
      # but billing access is restricted to admins by policy.
    ]
  })

  tags = {
    ManagedBy = "terraform"
    Ticket    = "EXSTNGIMPL-161"
  }
}
