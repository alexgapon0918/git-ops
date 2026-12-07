# DEPRECATED: IAM user replaced by OIDC role in iam-github-oidc.tf
# Remove after confirming OIDC is stable (retain access key for 30 days as rollback)
#
# IAM user and policies for GitHub Actions CI/CD

# IAM user for GitHub Actions
resource "aws_iam_user" "github_actions" {
  name = "goodloan-github-actions"
  path = "/cicd/"

  tags = {
    Name      = "goodloan-github-actions"
    Purpose   = "CI/CD for GitHub Actions"
    ManagedBy = "terraform"
  }
}

# Access key for GitHub Actions
resource "aws_iam_access_key" "github_actions" {
  user = aws_iam_user.github_actions.name
}

# Store credentials in Secrets Manager for easy retrieval
resource "aws_secretsmanager_secret" "github_actions_credentials" {
  name                    = "goodloan/github-actions-credentials"
  description             = "AWS credentials for GitHub Actions CI/CD"
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "github_actions_credentials" {
  secret_id = aws_secretsmanager_secret.github_actions_credentials.id
  secret_string = jsonencode({
    aws_access_key_id     = aws_iam_access_key.github_actions.id
    aws_secret_access_key = aws_iam_access_key.github_actions.secret
  })
}

# IAM policy for ECR access (push/pull images)
resource "aws_iam_user_policy" "github_actions_ecr" {
  name = "ecr-push-pull"
  user = aws_iam_user.github_actions.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ecr:GetAuthorizationToken"
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage",
          "ecr:PutImage",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:DescribeImages",
          "ecr:ListImages"
        ]
        Resource = [
          module.ecr.backend_repository_arn,
          module.ecr.calculations_repository_arn
        ]
      }
    ]
  })
}

# IAM policy for S3 access (frontend deployment)
resource "aws_iam_user_policy" "github_actions_s3" {
  name = "s3-frontend-deploy"
  user = aws_iam_user.github_actions.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:PutObject",
          "s3:GetObject",
          "s3:DeleteObject",
          "s3:ListBucket"
        ]
        Resource = [
          "arn:aws:s3:::goodloan-staging-frontend",
          "arn:aws:s3:::goodloan-staging-frontend/*",
          "arn:aws:s3:::goodloan-production-frontend",
          "arn:aws:s3:::goodloan-production-frontend/*"
        ]
      }
    ]
  })
}

# IAM policy for CloudFront invalidation
resource "aws_iam_user_policy" "github_actions_cloudfront" {
  name = "cloudfront-invalidation"
  user = aws_iam_user.github_actions.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "cloudfront:CreateInvalidation",
          "cloudfront:GetInvalidation",
          "cloudfront:ListInvalidations"
        ]
        Resource = "*"
      }
    ]
  })
}

# ReadOnlyAccess — covers s3:GetObject on state bucket, Describe*/List*/Get*
# on all AWS services (EC2, ECS, RDS, Route53, etc.) needed for terraform plan
resource "aws_iam_user_policy_attachment" "github_actions_readonly" {
  user       = aws_iam_user.github_actions.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

# secretsmanager:GetSecretValue is NOT included in ReadOnlyAccess —
# needed to refresh 7 managed secret_version resources during plan
resource "aws_iam_user_policy" "github_actions_secrets_read" {
  name = "secrets-read-for-plan"
  user = aws_iam_user.github_actions.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowSecretsReadForTerraformPlan"
        Effect = "Allow"
        Action = ["secretsmanager:GetSecretValue"]
        Resource = [
          "arn:aws:secretsmanager:us-east-1:281759638442:secret:staging/*",
          "arn:aws:secretsmanager:us-east-1:281759638442:secret:production/*"
        ]
      }
    ]
  })
}

# kms:Decrypt is NOT included in ReadOnlyAccess —
# needed for SOPS data "external" which calls KMS every plan
resource "aws_iam_user_policy" "github_actions_kms_decrypt" {
  name = "kms-sops-decrypt"
  user = aws_iam_user.github_actions.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowSopsDecrypt"
        Effect = "Allow"
        Action = ["kms:Decrypt"]
        Resource = [
          aws_kms_key.sops_staging.arn,
          aws_kms_key.sops_production.arn
        ]
      }
    ]
  })
}

# Terraform state write access — needed for terraform apply (deploy workflow)
resource "aws_iam_user_policy" "github_actions_terraform_state" {
  name = "terraform-state-write"
  user = aws_iam_user.github_actions.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "S3StateWrite"
        Effect = "Allow"
        Action = [
          "s3:PutObject",
          "s3:DeleteObject"
        ]
        Resource = "arn:aws:s3:::goodloan-terraform-state/*"
      },
      {
        Sid    = "DynamoDBLocking"
        Effect = "Allow"
        Action = [
          "dynamodb:PutItem",
          "dynamodb:DeleteItem"
        ]
        Resource = "arn:aws:dynamodb:us-east-1:281759638442:table/goodloan-terraform-locks"
      }
    ]
  })
}

# ECS deploy operations — managed policy (avoids 2048-byte inline limit)
# Covers ECS image tag deployments, the primary CI/CD use case
resource "aws_iam_policy" "github_actions_ecs_deploy" {
  name = "github-actions-ecs-deploy"
  path = "/cicd/"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ECSDeployment"
        Effect = "Allow"
        Action = [
          "ecs:RegisterTaskDefinition",
          "ecs:DeregisterTaskDefinition",
          "ecs:UpdateService",
          "ecs:CreateService",
          "ecs:DeleteService",
          "ecs:RunTask",
          "ecs:DescribeTasks",
          "ecs:TagResource"
        ]
        Resource = "*"
      },
      {
        Sid    = "IAMPassRole"
        Effect = "Allow"
        Action = "iam:PassRole"
        Resource = [
          "arn:aws:iam::281759638442:role/goodloan-*-ecs-*"
        ]
      },
      {
        Sid    = "ServiceDiscoveryWrite"
        Effect = "Allow"
        Action = [
          "servicediscovery:CreateService",
          "servicediscovery:UpdateService",
          "servicediscovery:DeleteService",
          "servicediscovery:RegisterInstance",
          "servicediscovery:DeregisterInstance"
        ]
        Resource = "*"
      },
      {
        Sid    = "AutoScalingWrite"
        Effect = "Allow"
        Action = [
          "application-autoscaling:RegisterScalableTarget",
          "application-autoscaling:DeregisterScalableTarget",
          "application-autoscaling:PutScalingPolicy",
          "application-autoscaling:DeleteScalingPolicy"
        ]
        Resource = "*"
      },
      {
        Sid    = "SecretsManagerWrite"
        Effect = "Allow"
        Action = [
          "secretsmanager:CreateSecret",
          "secretsmanager:PutSecretValue",
          "secretsmanager:UpdateSecret",
          "secretsmanager:DeleteSecret",
          "secretsmanager:TagResource"
        ]
        Resource = [
          "arn:aws:secretsmanager:us-east-1:281759638442:secret:staging/*",
          "arn:aws:secretsmanager:us-east-1:281759638442:secret:production/*"
        ]
      },
      {
        Sid    = "CloudWatchLogsWrite"
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:DeleteLogGroup",
          "logs:PutRetentionPolicy",
          "logs:TagLogGroup",
          "logs:TagResource"
        ]
        Resource = "arn:aws:logs:us-east-1:281759638442:log-group:/ecs/goodloan-*"
      }
    ]
  })
}

resource "aws_iam_user_policy_attachment" "github_actions_ecs_deploy" {
  user       = aws_iam_user.github_actions.name
  policy_arn = aws_iam_policy.github_actions_ecs_deploy.arn
}

# Outputs
output "github_actions_user_arn" {
  description = "ARN of the GitHub Actions IAM user"
  value       = aws_iam_user.github_actions.arn
}

output "github_actions_credentials_secret_arn" {
  description = "ARN of the Secrets Manager secret containing GitHub Actions credentials"
  value       = aws_secretsmanager_secret.github_actions_credentials.arn
}
