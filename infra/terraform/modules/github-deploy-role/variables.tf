# ARN of the GitHub OIDC provider managed by bootstrap.
variable "github_oidc_provider_arn" {
  description = "ARN of the existing GitHub Actions OIDC provider"
  type        = string
}

# ECR repositories that GitHub Actions can publish application images to.
variable "ecr_repository_arns" {
  description = "ARNs of the ECR repositories approved for CI/CD image publishing"
  type        = list(string)
}

# ECS services that GitHub Actions is authorised to deploy.
variable "ecs_service_arns" {
  description = "ARNs of ECS services approved for GitHub Actions deployments"
  type        = list(string)
}

# IAM roles that GitHub Actions may pass to ECS task definitions.
variable "ecs_pass_role_arns" {
  description = "Approved ECS execution and application task role ARNs"
  type        = list(string)
}

# ECS task-definition families GitHub Actions is allowed to deploy.
variable "ecs_task_definition_families" {
  description = "Approved ECS task-definition family names"
  type        = list(string)
}

# Restrict ECS service updates to application task definitions only.
variable "ecs_service_task_definition_families" {
  description = "Task-definition families approved for ECS service deployments"
  type        = list(string)
}
