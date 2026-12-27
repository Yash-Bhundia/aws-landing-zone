locals {
  # Repos that can sign in to AWS from GitHub Actions
  repos = [
    "Yash-Bhundia@186961408/aws-landing-zone@1488620071",
    "Yash-Bhundia@186961408/aws-finops-engine@1492842360",
    "Yash-Bhundia@186961408/aws-resilient-shop@1514080854",
  ]
}

# Lets AWS trust sign-ins from GitHub Actions
resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

# Read-only: previews changes on pull requests
resource "aws_iam_role" "github_plan" {
  name = "github-plan"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRoleWithWebIdentity"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:sub" = [for repo in local.repos : "repo:${repo}:pull_request"]
        }
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "github_plan" {
  role       = aws_iam_role.github_plan.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

# Full access: builds changes, but only from the main branch
resource "aws_iam_role" "github_apply" {
  name = "github-apply"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRoleWithWebIdentity"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:sub" = [for repo in local.repos : "repo:${repo}:ref:refs/heads/main"]
        }
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "github_apply" {
  #checkov:skip=CKV_AWS_274:Terraform manages IAM and many services, and only the main branch can use this role
  role       = aws_iam_role.github_apply.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

output "plan_role_arn" {
  value = aws_iam_role.github_plan.arn
}

output "apply_role_arn" {
  value = aws_iam_role.github_apply.arn
}