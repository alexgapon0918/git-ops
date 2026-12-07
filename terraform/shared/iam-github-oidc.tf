# GitHub Actions OIDC Provider
# One per AWS account. AWS trusts GitHub's root CA — thumbprint is effectively ignored.
resource "aws_iam_openid_connect_provider" "github_actions" {
  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = ["6938fd4d98bab03faadb97b34396831e3780aea1"]

  tags = {
    Name      = "github-actions-oidc"
    ManagedBy = "terraform"
  }
}

# IAM Role — assumed by GitHub Actions in goodloan-ai/git-ops via OIDC
resource "aws_iam_role" "github_actions_oidc" {
  name                 = "github-actions-terraform"
  path                 = "/cicd/"
  max_session_duration = 3600

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Federated = aws_iam_openid_connect_provider.github_actions.arn
        }
        Action = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = {
            "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          }
          StringLike = {
            "token.actions.githubusercontent.com:sub" = [
              "repo:goodloan-ai/git-ops:*",
              "repo:goodloan-ai/lambdas:*",
            ]
          }
        }
      }
    ]
  })

  tags = {
    Name      = "github-actions-terraform"
    ManagedBy = "terraform"
  }
}

# AdministratorAccess — scoped by the OIDC trust policy to only this repo.
# PowerUserAccess explicitly denies iam:CreateRole etc., which Terraform needs
# for ECS task roles, VPC flow log roles, OTEL roles, etc.
resource "aws_iam_role_policy_attachment" "github_actions_oidc_admin" {
  role       = aws_iam_role.github_actions_oidc.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

output "github_actions_oidc_role_arn" {
  description = "Store as GitHub Actions secret: AWS_ROLE_ARN"
  value       = aws_iam_role.github_actions_oidc.arn
}
