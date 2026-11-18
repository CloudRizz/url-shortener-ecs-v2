
# Define resource names shared with the dev environment.
locals {
  github_deploy_project_name = "url-shortener-ecs-v2"
  github_deploy_environment  = "dev"
  github_deploy_name_prefix  = "urlsv2-dev"

  # Three application services deployed through ECS.
  github_deploy_services = [
    "api",
    "worker",
    "dashboard"
  ]

  # Database-init requires an image but is not an ECS service.
  github_deploy_ecr_repositories = concat(
    local.github_deploy_services,
    ["database-init"]
  )
}

# Retrieve the current AWS account, region and partition.
data "aws_caller_identity" "github_deploy" {}

data "aws_region" "github_deploy" {}

data "aws_partition" "github_deploy" {}

# Create the GitHub Actions deployment role independently of the dev stack.
module "github_deploy_role" {
  source = "../modules/github-deploy-role"

  # Reuse the existing GitHub OIDC provider managed by bootstrap.
  github_oidc_provider_arn = aws_iam_openid_connect_provider.github.arn

  # Allow image publishing to the four approved ECR repositories.
  ecr_repository_arns = [
    for repository in local.github_deploy_ecr_repositories :
    "arn:${data.aws_partition.github_deploy.partition}:ecr:${data.aws_region.github_deploy.region}:${data.aws_caller_identity.github_deploy.account_id}:repository/${local.github_deploy_project_name}-${local.github_deploy_environment}-${repository}"
  ]

  # Restrict service deployments to the three approved ECS services.
  ecs_service_arns = [
    for service in local.github_deploy_services :
    "arn:${data.aws_partition.github_deploy.partition}:ecs:${data.aws_region.github_deploy.region}:${data.aws_caller_identity.github_deploy.account_id}:service/${local.github_deploy_name_prefix}-cluster/${local.github_deploy_name_prefix}-${service}"
  ]

  # Allow passing only approved ECS execution and task roles.
  ecs_pass_role_arns = concat(
    [
      # Shared ECS execution role.
      "arn:${data.aws_partition.github_deploy.partition}:iam::${data.aws_caller_identity.github_deploy.account_id}:role/${local.github_deploy_project_name}-${local.github_deploy_environment}-ecs-execution"
    ],
    [
      # Application task roles.
      for service in local.github_deploy_services :
      "arn:${data.aws_partition.github_deploy.partition}:iam::${data.aws_caller_identity.github_deploy.account_id}:role/${local.github_deploy_project_name}-${local.github_deploy_environment}-${service}-task"
    ],
    [
      # Database initialisation execution and task roles.
      "arn:${data.aws_partition.github_deploy.partition}:iam::${data.aws_caller_identity.github_deploy.account_id}:role/${local.github_deploy_project_name}-${local.github_deploy_environment}-database-init-execution",
      "arn:${data.aws_partition.github_deploy.partition}:iam::${data.aws_caller_identity.github_deploy.account_id}:role/${local.github_deploy_project_name}-${local.github_deploy_environment}-database-init-task"
    ]
  )

  # Restrict task-definition registration to approved families.
  ecs_task_definition_families = concat(
    [
      for service in local.github_deploy_services :
      "${local.github_deploy_name_prefix}-${service}"
    ],
    [
      "${local.github_deploy_name_prefix}-database-init"
    ]
  )
  # Only application task definitions may update ECS services.
  ecs_service_task_definition_families = [
    for service in local.github_deploy_services :
    "${local.github_deploy_name_prefix}-${service}"
  ]
}
