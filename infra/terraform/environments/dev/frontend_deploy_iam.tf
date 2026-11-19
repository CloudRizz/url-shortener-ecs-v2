
# Dedicated GitHub Actions role for deploying the React frontend.
# Reuses the account-level OIDC provider managed by bootstrap.

data "aws_caller_identity" "frontend_deploy" {}

data "aws_iam_policy_document" "frontend_deploy_trust" {
  statement {
    sid     = "GitHubFrontendDeployment"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [data.aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values = [
        "repo:CloudRizz@154384774/url-shortener-ecs-v2@1424591838:environment:dev"
      ]
    }
  }
}

resource "aws_iam_role" "frontend_deploy" {
  name               = "url-shortener-ecs-v2-dev-github-frontend-deploy"
  assume_role_policy = data.aws_iam_policy_document.frontend_deploy_trust.json

  tags = {
    Project     = "url-shortener-ecs-v2"
    Environment = "dev"
    ManagedBy   = "Terraform"
  }
}

data "aws_iam_policy_document" "frontend_deploy" {
  statement {
    sid = "ListFrontendBucket"

    actions = ["s3:ListBucket"]
    resources = [
      "arn:aws:s3:::${module.frontend_hosting.bucket_name}"
    ]
  }

  statement {
    sid = "ManageFrontendAssets"

    actions = [
      "s3:PutObject",
      "s3:DeleteObject"
    ]

    resources = [
      "arn:aws:s3:::${module.frontend_hosting.bucket_name}/*"
    ]
  }

  statement {
    sid     = "InvalidateFrontendDistribution"
    actions = ["cloudfront:CreateInvalidation"]

    resources = [
      "arn:aws:cloudfront::${data.aws_caller_identity.frontend_deploy.account_id}:distribution/${module.frontend_hosting.cloudfront_distribution_id}"
    ]
  }
}

resource "aws_iam_role_policy" "frontend_deploy" {
  name   = "frontend-deployment"
  role   = aws_iam_role.frontend_deploy.id
  policy = data.aws_iam_policy_document.frontend_deploy.json
}
