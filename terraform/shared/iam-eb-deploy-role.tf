# EXSTNGIMPL-161 Phase 1.5: OIDC Role for EB Deployments
# This creates a SEPARATE role from github-actions-terraform (which has AdminAccess).
#
# Note: EB CLI (awsebcli) requires broad permissions during eb init + eb deploy.
# Scoped permissions caused cascading failures (CreateApplication, DescribeConfigurationSettings,
# s3:ListBucketMultipartUploads). This policy grants full EB + supporting services access
# but excludes IAM (except PassRole), RDS, Lambda, Cognito, and other non-EB services.
#
# NOTE: Uses data.aws_caller_identity.current from main.tf (not redeclared here)

# OIDC role for internal_sales_app EB deployment
resource "aws_iam_role" "eb_deploy" {
  name = "goodloan-eb-deploy"
  path = "/cicd/"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Federated = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:oidc-provider/token.actions.githubusercontent.com"
        }
        Action = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringLike = {
            "token.actions.githubusercontent.com:sub" = [
              "repo:goodloan-ai/internal_sales_app:ref:refs/heads/beanstalk",
              "repo:goodloan-ai/internal_sales_app:ref:refs/heads/main"
            ]
          }
          StringEquals = {
            "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          }
        }
      }
    ]
  })

  tags = {
    Name      = "goodloan-eb-deploy"
    ManagedBy = "terraform"
    Purpose   = "CI/CD OIDC role for Elastic Beanstalk deployments"
    Ticket    = "EXSTNGIMPL-161"
  }
}

# EB deploy policy — broad EB + supporting services, excludes IAM/RDS/Lambda/Cognito
resource "aws_iam_policy" "eb_deploy" {
  name        = "goodloan-eb-deploy-policy"
  description = "Permissions for Elastic Beanstalk deployment via CI/CD (EXSTNGIMPL-161)"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ElasticBeanstalkFull"
        Effect   = "Allow"
        Action   = "elasticbeanstalk:*"
        Resource = "*"
      },
      {
        Sid    = "S3Full"
        Effect = "Allow"
        Action = "s3:*"
        Resource = [
          "arn:aws:s3:::elasticbeanstalk-*",
          "arn:aws:s3:::elasticbeanstalk-*/*",
        ]
      },
      {
        Sid      = "CloudFormationFull"
        Effect   = "Allow"
        Action   = "cloudformation:*"
        Resource = "*"
      },
      {
        Sid    = "EC2AutoScaling"
        Effect = "Allow"
        Action = [
          "ec2:*",
          "autoscaling:*",
        ]
        Resource = "*"
      },
      {
        Sid      = "Logs"
        Effect   = "Allow"
        Action   = "logs:*"
        Resource = "*"
      },
      {
        Sid      = "SNS"
        Effect   = "Allow"
        Action   = "sns:*"
        Resource = "*"
      },
      {
        Sid      = "SQS"
        Effect   = "Allow"
        Action   = "sqs:*"
        Resource = "*"
      },
      {
        Sid    = "PassRole"
        Effect = "Allow"
        Action = "iam:PassRole"
        Resource = [
          "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/aws-elasticbeanstalk-*",
        ]
      },
    ]
  })

  tags = {
    ManagedBy = "terraform"
    Ticket    = "EXSTNGIMPL-161"
  }
}

resource "aws_iam_role_policy_attachment" "eb_deploy" {
  role       = aws_iam_role.eb_deploy.name
  policy_arn = aws_iam_policy.eb_deploy.arn
}

output "eb_deploy_role_arn" {
  value       = aws_iam_role.eb_deploy.arn
  description = "ARN for the EB deployment OIDC role (use in internal_sales_app CI workflow)"
}
