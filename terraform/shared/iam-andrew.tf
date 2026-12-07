# =============================================================================
# IAM Policy: andrew (Tech Lead / Infrastructure Auditor)
# =============================================================================
# Based on 90-day CloudTrail analysis (EXSTNGIMPL-161)
# Date range captured: 2026-03-27 to 2026-03-29 (~2 days, 1000 events capped)
# Pattern: 983 read / 17 write events
# Write actions observed: AdminInitiateAuth (12 -- auth testing EXSTNGIMPL-89),
#   CreateInvalidation (3), AdminSetUserPassword (1), UpdateUserPoolClient (1)
# Note: 366 LookupEvents + 96 ThrottlingExceptions are from this audit itself.
# Primary pattern is IAM audit lookups + infrastructure inspection.
# =============================================================================

resource "aws_iam_policy" "user_andrew_scoped" {
  name        = "goodloan-andrew-scoped"
  description = "Scoped permissions for andrew based on 90-day CloudTrail usage (EXSTNGIMPL-161)"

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

      # ----- IAM: read-only auditor pattern (291 events) -----
      # Heavy IAM inspection: GetRole (102), ListAttachedUserPolicies (30),
      # ListGroupsForUser (30), ListMFADevices (29), ListAccessKeys (25).
      # Read-only -- no policy modification allowed.
      {
        Sid    = "IAMAuditReadOnly"
        Effect = "Allow"
        Action = [
          "iam:GetRole",
          "iam:GetPolicy",
          "iam:GetPolicyVersion",
          "iam:GetRolePolicy",
          "iam:GetUserPolicy",
          "iam:GetGroupPolicy",
          "iam:GetGroup",
          "iam:ListUsers",
          "iam:ListRoles",
          "iam:ListGroups",
          "iam:ListPolicies",
          "iam:ListAttachedUserPolicies",
          "iam:ListAttachedRolePolicies",
          "iam:ListAttachedGroupPolicies",
          "iam:ListGroupsForUser",
          "iam:ListUserPolicies",
          "iam:ListRolePolicies",
          "iam:ListGroupPolicies",
          "iam:ListMFADevices",
          "iam:ListAccessKeys",
          "iam:ListUserTags",
          "iam:ListRoleTags",
          "iam:GenerateCredentialReport",
          "iam:GetCredentialReport",
          "iam:GetAccountSummary",
          "iam:GetAccountAuthorizationDetails"
        ]
        Resource = "*"
      },

      # ----- CloudTrail: LookupEvents (366 events -- from audit runs) -----
      {
        Sid    = "CloudTrailReadOnly"
        Effect = "Allow"
        Action = [
          "cloudtrail:LookupEvents",
          "cloudtrail:GetTrailStatus",
          "cloudtrail:DescribeTrails",
          "cloudtrail:ListTrails"
        ]
        Resource = "*"
      },

      # ----- Lambda: read-only (78 events) -----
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

      # ----- Cognito: read + auth testing + scoped writes (42 events, 14 writes) -----
      # AdminInitiateAuth (12) = auth flow testing (EXSTNGIMPL-89)
      # AdminSetUserPassword (1) = user support
      # UpdateUserPoolClient (1) = client config update
      {
        Sid    = "CognitoReadOnly"
        Effect = "Allow"
        Action = [
          "cognito-idp:DescribeUserPool",
          "cognito-idp:DescribeUserPoolClient",
          "cognito-idp:ListUsers",
          "cognito-idp:ListUserPools",
          "cognito-idp:ListUserPoolClients",
          "cognito-idp:AdminGetUser"
        ]
        Resource = "*"
      },
      {
        Sid    = "CognitoWriteScoped"
        Effect = "Allow"
        Action = [
          "cognito-idp:AdminInitiateAuth",
          "cognito-idp:AdminRespondToAuthChallenge",
          "cognito-idp:AdminSetUserPassword",
          "cognito-idp:UpdateUserPoolClient"
        ]
        Resource = "*"
      },

      # ----- Elastic Beanstalk: read-only (22 events) -----
      {
        Sid    = "ElasticBeanstalkReadOnly"
        Effect = "Allow"
        Action = [
          "elasticbeanstalk:DescribeEnvironments",
          "elasticbeanstalk:DescribeEnvironmentResources",
          "elasticbeanstalk:DescribeEnvironmentHealth",
          "elasticbeanstalk:DescribeApplications",
          "elasticbeanstalk:DescribeApplicationVersions",
          "elasticbeanstalk:DescribeConfigurationSettings",
          "elasticbeanstalk:DescribeEvents",
          "elasticbeanstalk:ListAvailableSolutionStacks"
        ]
        Resource = "*"
      },

      # ----- CloudWatch Logs: read-only (19 events -- FilterLogEvents) -----
      {
        Sid    = "CloudWatchLogsReadOnly"
        Effect = "Allow"
        Action = [
          "cloudwatch:DescribeAlarms",
          "cloudwatch:GetMetricData",
          "cloudwatch:GetMetricStatistics",
          "cloudwatch:ListMetrics",
          "logs:DescribeMetricFilters",
          "logs:DescribeLogGroups",
          "logs:DescribeLogStreams",
          "logs:FilterLogEvents",
          "logs:GetLogEvents",
          "logs:GetQueryResults"
        ]
        Resource = "*"
      },

      # ----- CloudFront: read + CreateInvalidation (14 read + 3 write events) -----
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

      # ----- Amplify: read-only (13 events) -----
      {
        Sid    = "AmplifyReadOnly"
        Effect = "Allow"
        Action = [
          "amplify:GetApp",
          "amplify:GetBranch",
          "amplify:ListApps",
          "amplify:ListBranches",
          "amplify:ListDomainAssociations"
        ]
        Resource = "*"
      },

      # ----- CloudFormation: read-only (3 events) -----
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

      # ----- API Gateway: read-only (1 event) -----
      {
        Sid    = "APIGatewayReadOnly"
        Effect = "Allow"
        Action = [
          "apigateway:GET"
        ]
        Resource = "arn:aws:apigateway:*::/*"
      },

      # ----- S3: read-only (2 events) -----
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

      # ----- AutoScaling: read-only (2 events) -----
      {
        Sid    = "AutoScalingReadOnly"
        Effect = "Allow"
        Action = [
          "autoscaling:DescribeAutoScalingGroups",
          "autoscaling:DescribeAutoScalingInstances",
          "autoscaling:DescribeLaunchConfigurations"
        ]
        Resource = "*"
      },

      # ----- SNS: read-only (7 events) -----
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

      # ----- KMS: Decrypt for console operations (132 events) -----
      {
        Sid    = "KMSDecrypt"
        Effect = "Allow"
        Action = [
          "kms:Decrypt",
          "kms:DescribeKey"
        ]
        Resource = "*"
      },

      # ----- STS: identity check (1 event) -----
      {
        Sid    = "STSIdentity"
        Effect = "Allow"
        Action = [
          "sts:GetCallerIdentity"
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
