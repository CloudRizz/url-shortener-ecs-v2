# ARN of the GitHub OIDC provider managed by bootstrap.
variable "github_oidc_provider_arn" {
  description = "ARN of the existing GitHub Actions OIDC provider"
  type        = string
}
