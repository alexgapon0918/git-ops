# OIDC role for goodloan-ai/goodloanai-webapp-app GitHub Actions deploy.
# Scope: legacy test-net only. NO production access.
# Consumed by: .github/workflows/deploy-test-net.yml in the webapp repo.

resource "aws_iam_role" "goodloanai_webapp_deploy" {
  name                 = "goodloan-webapp-deploy"
  path                 = "/cicd/"
  max_session_duration = 3600

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = aws_iam_openid_connect_provider.github_actions.arn
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
        }
        # Permit push-to-main AND manual workflow_dispatch from the webapp repo.
        # The environment claim form covers reruns from feature branches when
        # the workflow targets the `test-net` GitHub Environment.
        StringLike = {
          "token.actions.githubusercontent.com:sub" = [
            "repo:goodloan-ai/goodloanai-webapp-app:ref:refs/heads/main",
            "repo:goodloan-ai/goodloanai-webapp-app:environment:test-net"
          ]
        }
      }
    }]
  })

  tags = {
    ManagedBy = "terraform"
    Ticket    = "EXSTNGIMPL-XXX"
  }
}

resource "aws_iam_role_policy" "goodloanai_webapp_deploy" {
  name = "goodloan-webapp-deploy-policy"
  role = aws_iam_role.goodloanai_webapp_deploy.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "S3TestNetBucket"
        Effect = "Allow"
        Action = [
          "s3:PutObject",
          "s3:GetObject",
          "s3:DeleteObject",
          "s3:ListBucket",
        ]
        Resource = [
          "arn:aws:s3:::goodloanaiwebappapp-20240524194442-hostingbucket-test",
          "arn:aws:s3:::goodloanaiwebappapp-20240524194442-hostingbucket-test/*",
        ]
      },
      {
        Sid    = "CloudFrontInvalidateTestNet"
        Effect = "Allow"
        Action = [
          "cloudfront:CreateInvalidation",
          "cloudfront:GetInvalidation",
          "cloudfront:ListInvalidations",
        ]
        Resource = "arn:aws:cloudfront::${data.aws_caller_identity.current.account_id}:distribution/E56Q261PBYE86"
      },
    ]
  })
}

output "goodloan_webapp_deploy_role_arn" {
  value       = aws_iam_role.goodloanai_webapp_deploy.arn
  description = "ARN to paste into goodloan-ai/goodloanai-webapp-app's AWS_DEPLOY_ROLE_ARN GitHub Actions secret"
}

# OIDC role for goodloan-ai/goodloanai-webapp-app GitHub Actions PROD deploy.
# Scope: legacy main-net (goodloan.ai / www.goodloan.ai) only. Hardened: trust
# subject is :environment:main-net only — no refs/heads/main fallback. The role
# can ONLY be assumed by workflows that explicitly declare `environment: main-net`,
# preventing stray prod deploys even without a human approval gate.
# Consumed by: .github/workflows/deploy-main-net.yml in the webapp repo
# (workflow uses environment-scoped secrets in the `main-net` GitHub Environment).
resource "aws_iam_role" "goodloanai_webapp_deploy_main_net" {
  name                 = "goodloan-webapp-deploy-main-net"
  path                 = "/cicd/"
  max_session_duration = 3600

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Federated = aws_iam_openid_connect_provider.github_actions.arn
      }
      Action = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          # Single subject by design: only workflows that name `environment: main-net`
          # can assume this role. `refs/heads/main` is intentionally NOT included.
          # Using StringEquals (not StringLike) — exact match, no wildcards.
          "token.actions.githubusercontent.com:sub" = "repo:goodloan-ai/goodloanai-webapp-app:environment:main-net"
        }
      }
    }]
  })

  tags = {
    ManagedBy = "terraform"
  }
}

resource "aws_iam_role_policy" "goodloanai_webapp_deploy_main_net" {
  name = "goodloan-webapp-deploy-main-net-policy"
  role = aws_iam_role.goodloanai_webapp_deploy_main_net.id

  # Resources below are owned by the 2024 Amplify CloudFormation stack
  # `amplify-goodloanaiwebappapp-dev-38568-hostingS3AndCloudFront-BNIOM2F6VO1E`,
  # NOT by Terraform. Bucket name's "-dev" suffix is the Amplify app ID, not
  # an environment marker — this is the prod bucket fronted by goodloan.ai.
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "S3MainNetBucket"
        Effect = "Allow"
        Action = [
          "s3:PutObject",
          "s3:GetObject",
          "s3:DeleteObject",
          "s3:ListBucket",
        ]
        Resource = [
          "arn:aws:s3:::goodloanaiwebappapp-20240524194442-hostingbucket-dev",
          "arn:aws:s3:::goodloanaiwebappapp-20240524194442-hostingbucket-dev/*",
        ]
      },
      {
        Sid    = "CloudFrontInvalidateMainNet"
        Effect = "Allow"
        Action = [
          "cloudfront:CreateInvalidation",
          "cloudfront:GetInvalidation",
          "cloudfront:ListInvalidations",
        ]
        Resource = "arn:aws:cloudfront::${data.aws_caller_identity.current.account_id}:distribution/E230GTDTWOSOQ5"
      },
    ]
  })
}

output "goodloan_webapp_deploy_main_net_role_arn" {
  value       = aws_iam_role.goodloanai_webapp_deploy_main_net.arn
  description = "ARN to set as the AWS_DEPLOY_ROLE_ARN secret on the `main-net` GitHub Environment in goodloan-ai/goodloanai-webapp-app"
}
