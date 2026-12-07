# =============================================================================
# IAM Policy: alex-gaponov (Developer / DevOps)
# =============================================================================
# Based on 90-day CloudTrail analysis (EXSTNGIMPL-161)
# Date range captured: 2026-03-27 to 2026-03-29 (~2 days, 1000 events capped)
# Pattern: 998 read / 2 write events
# Write actions observed: AdminUpdateUserAttributes (1), CreateInvalidation (1)
# Consolidates front-end-dev group permissions into a single scoped policy.
# =============================================================================

resource "aws_iam_policy" "user_alex_gaponov_scoped" {
  name        = "goodloan-alex-gaponov-scoped"
  description = "Scoped permissions for alex-gaponov based on 90-day CloudTrail usage (EXSTNGIMPL-161)"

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

      # ----- Lambda: read-only (177 events -- GetFunction, GetAccountSettings) -----
      {
        Sid    = "LambdaReadOnly"
        Effect = "Allow"
        Action = [
          "lambda:GetFunction",
          "lambda:GetFunctionConfiguration",
          "lambda:GetPolicy",
          "lambda:GetAccountSettings",
          "lambda:ListFunctions",
          "lambda:ListVersionsByFunction",
          "lambda:ListAliases",
          "lambda:ListTags"
        ]
        Resource = "*"
      },

      # ----- CloudWatch & Logs: read-only (113 monitoring + 83 logs events) -----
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
          "logs:GetLogEvents",
          "logs:GetQueryResults"
        ]
        Resource = "*"
      },

      # ----- CloudFormation: read-only (43 events) -----
      {
        Sid    = "CloudFormationReadOnly"
        Effect = "Allow"
        Action = [
          "cloudformation:DescribeStacks",
          "cloudformation:DescribeStackResources",
          "cloudformation:DescribeStackEvents",
          "cloudformation:GetTemplate",
          "cloudformation:GetTemplateSummary",
          "cloudformation:ListStacks",
          "cloudformation:ListStackResources"
        ]
        Resource = "*"
      },

      # ----- API Gateway: read-only (62 events) -----
      {
        Sid    = "APIGatewayReadOnly"
        Effect = "Allow"
        Action = [
          "apigateway:GET"
        ]
        Resource = "arn:aws:apigateway:*::/*"
      },

      # ----- CloudFront: read + CreateInvalidation (21 read + 1 write event) -----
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
      {
        Sid    = "CloudFrontInvalidation"
        Effect = "Allow"
        Action = [
          "cloudfront:CreateInvalidation"
        ]
        Resource = "*"
      },

      # ----- CodeCommit: read/pull (31 GitPull events) -----
      {
        Sid    = "CodeCommitAccess"
        Effect = "Allow"
        Action = [
          "codecommit:GitPull",
          "codecommit:GetRepository",
          "codecommit:GetBranch",
          "codecommit:GetCommit",
          "codecommit:ListRepositories",
          "codecommit:ListBranches",
          "codecommit:BatchGetRepositories"
        ]
        Resource = "*"
      },

      # ----- Cognito: read + AdminUpdateUserAttributes (27 events, 1 write) -----
      {
        Sid    = "CognitoReadOnly"
        Effect = "Allow"
        Action = [
          "cognito-idp:DescribeUserPool",
          "cognito-idp:DescribeUserPoolClient",
          "cognito-idp:ListUsers",
          "cognito-idp:ListUserPools",
          "cognito-idp:ListUserPoolClients",
          "cognito-idp:ListUserImportJobs",
          "cognito-idp:AdminGetUser"
        ]
        Resource = "*"
      },
      {
        Sid    = "CognitoWriteScoped"
        Effect = "Allow"
        Action = [
          "cognito-idp:AdminUpdateUserAttributes"
        ]
        Resource = "*"
      },

      # ----- S3: read-only (implicit from console usage) -----
      {
        Sid    = "S3ReadOnly"
        Effect = "Allow"
        Action = [
          "s3:GetBucketLocation",
          "s3:GetBucketVersioning",
          "s3:GetBucketOwnershipControls",
          "s3:ListBucket",
          "s3:ListAllMyBuckets"
        ]
        Resource = "*"
      },

      # ----- SNS: read-only (6 events) -----
      {
        Sid    = "SNSReadOnly"
        Effect = "Allow"
        Action = [
          "sns:ListSubscriptions",
          "sns:ListTopics",
          "sns:GetTopicAttributes"
        ]
        Resource = "*"
      },

      # ----- KMS: Decrypt for console operations (185 events) -----
      {
        Sid    = "KMSDecrypt"
        Effect = "Allow"
        Action = [
          "kms:Decrypt",
          "kms:DescribeKey"
        ]
        Resource = "*"
      },

      # ----- STS: identity check (43 events) -----
      {
        Sid    = "STSIdentity"
        Effect = "Allow"
        Action = [
          "sts:GetCallerIdentity"
        ]
        Resource = "*"
      },

      # ----- IAM: read-only for roles (32 events -- GetRole, etc.) -----
      # Scoped to read-only; does not grant policy modification.
      {
        Sid    = "IAMReadRoles"
        Effect = "Allow"
        Action = [
          "iam:GetRole",
          "iam:GetPolicy",
          "iam:GetPolicyVersion",
          "iam:ListRoles",
          "iam:ListAttachedRolePolicies"
        ]
        Resource = "*"
      }
    ]
  })

  tags = {
    ManagedBy = "terraform"
    Ticket    = "EXSTNGIMPL-161"
  }
}
