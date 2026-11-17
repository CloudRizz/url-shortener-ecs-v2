# ============================================================
# GitHub Actions - AWS OIDC Identity Provider
# ============================================================

# Allow AWS IAM to validate identity tokens issued by GitHub Actions.
# This does not grant AWS permissions by itself.
resource "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"

  # AWS STS is the intended audience for GitHub's OIDC tokens.
  client_id_list = ["sts.amazonaws.com"]

  tags = {
    Name = "github-actions-oidc"
  }
}
