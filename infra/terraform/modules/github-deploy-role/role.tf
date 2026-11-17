# ============================================================
# GitHub Actions - ECS Deployment IAM Role
# ============================================================

# Dedicated role assumed by GitHub Actions through OIDC.
# Deployment permissions will be attached separately.
resource "aws_iam_role" "github_deploy" {
  name = "url-shortener-ecs-v2-dev-github-deploy"

  assume_role_policy = data.aws_iam_policy_document.github_assume_role.json

  tags = {
    Name        = "url-shortener-ecs-v2-dev-github-deploy"
    Environment = "dev"
    ManagedBy   = "Terraform"
  }
}
