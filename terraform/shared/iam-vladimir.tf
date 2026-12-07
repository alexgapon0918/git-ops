# =============================================================================
# IAM Policy: vladimir (Developer / Cognito Admin)
# =============================================================================
# Based on 90-day CloudTrail analysis (EXSTNGIMPL-161)
# Date range captured: 2026-03-05 to 2026-03-27 (~22 days, 1000 events capped)
# Pattern: 985 read / 15 write events
# Write actions observed: ConsoleLogin (8), AdminSetUserPassword (4),
#   AdminConfirmSignUp (1), AdminDeleteUser (1), AdminCreateUser (1)
# Primary Cognito administrator -- only user performing user CRUD operations.
# =============================================================================

resource "aws_iam_policy" "user_vladimir_scoped" {
  name        = "goodloan-vladimir-scoped"
  description = "Scoped permissions for vladimir based on 90-day CloudTrail usage (EXSTNGIMPL-161)"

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

      # ----- Cognito: read + admin user management (95 events, 7 writes) -----
      # vladimir is the primary Cognito admin -- needs full user lifecycle.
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
        Sid    = "CognitoAdminWrite"
        Effect = "Allow"
        Action = [
          "cognito-idp:AdminCreateUser",
          "cognito-idp:AdminDeleteUser",
          "cognito-idp:AdminConfirmSignUp",
          "cognito-idp:AdminSetUserPassword"
        ]
        Resource = "*"
      },

      # ----- CodeCommit: read/pull+push (54 events) -----
      # Active CodeCommit user -- needs both pull and push for development.
      {
        Sid    = "CodeCommitAccess"
        Effect = "Allow"
        Action = [
          "codecommit:GitPull",
          "codecommit:GitPush",
          "codecommit:GetRepository",
          "codecommit:GetBranch",
          "codecommit:GetCommit",
          "codecommit:ListRepositories",
          "codecommit:ListBranches",
          "codecommit:BatchGetRepositories",
          "codecommit:CreatePullRequest",
          "codecommit:GetPullRequest",
          "codecommit:ListPullRequests"
        ]
        Resource = "*"
      },

      # ----- RDS: read-only (42 events -- DescribeAccountAttributes, etc.) -----
      {
        Sid    = "RDSReadOnly"
        Effect = "Allow"
        Action = [
          "rds:DescribeDBInstances",
          "rds:DescribeDBClusters",
          "rds:DescribeAccountAttributes",
          "rds:DescribeDBSnapshots",
          "rds:DescribeDBSubnetGroups",
          "rds:DescribeEventSubscriptions",
          "rds:ListTagsForResource"
        ]
        Resource = "*"
      },

      # ----- Lambda: read-only (69 events) -----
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

      # ----- CloudFormation: read-only (10 events) -----
      {
        Sid    = "CloudFormationReadOnly"
        Effect = "Allow"
        Action = [
          "cloudformation:DescribeStacks",
          "cloudformation:DescribeStackResources",
          "cloudformation:GetTemplate",
          "cloudformation:ListStacks"
        ]
        Resource = "*"
      },

      # ----- CloudFront: read-only (9 events) -----
      {
        Sid    = "CloudFrontReadOnly"
        Effect = "Allow"
        Action = [
          "cloudfront:GetDistribution",
          "cloudfront:GetDistributionConfig",
          "cloudfront:ListDistributions"
        ]
        Resource = "*"
      },

      # ----- API Gateway: read-only (8 events) -----
      {
        Sid    = "APIGatewayReadOnly"
        Effect = "Allow"
        Action = [
          "apigateway:GET"
        ]
        Resource = "arn:aws:apigateway:*::/*"
      },

      # ----- S3: read-only (9 events) -----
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

      # ----- CloudWatch Logs: read-only (implicit from Lambda console browsing) -----
      {
        Sid    = "CloudWatchLogsReadOnly"
        Effect = "Allow"
        Action = [
          "cloudwatch:DescribeAlarms",
          "cloudwatch:GetMetricData",
          "logs:DescribeLogGroups",
          "logs:DescribeLogStreams",
          "logs:FilterLogEvents",
          "logs:GetLogEvents"
        ]
        Resource = "*"
      },

      # ----- SNS: read-only (17 events) -----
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

      # ----- KMS: Decrypt for console operations (116 events) -----
      {
        Sid    = "KMSDecrypt"
        Effect = "Allow"
        Action = [
          "kms:Decrypt",
          "kms:DescribeKey"
        ]
        Resource = "*"
      },

      # ----- STS: identity check (23 events) -----
      {
        Sid    = "STSIdentity"
        Effect = "Allow"
        Action = [
          "sts:GetCallerIdentity"
        ]
        Resource = "*"
      },

      # ----- IAM: read-only (11 events) -----
      {
        Sid    = "IAMReadOnly"
        Effect = "Allow"
        Action = [
          "iam:GetRole",
          "iam:GetPolicy",
          "iam:ListRoles"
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
