# ============================================================
# GitHub Actions - Deployment Role Trust Policy
# ============================================================

# Trust only GitHub Actions running in the approved dev environment.
data "aws_iam_policy_document" "github_assume_role" {
  statement {
    sid     = "GitHubActionsDevDeployment"
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type = "Federated"

      identifiers = [
        var.github_oidc_provider_arn
      ]
    }

    # Verify the token was issued for AWS STS.
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"

      values = ["sts.amazonaws.com"]
    }

    # Restrict authentication to this repository's dev environment.
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"

      values = [
        "repo:CloudRizz@154384774/url-shortener-ecs-v2@1424591838:environment:dev"
      ]
    }
  }
}
