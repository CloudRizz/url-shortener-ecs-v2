
# Define the resource names shared with the dev environment.
locals {
  github_deploy_project_name = "url-shortener-ecs-v2"
  github_deploy_environment  = "dev"
  github_deploy_name_prefix  = "urlsv2-dev"

  github_deploy_services = [
    "api",
    "worker",
    "dashboard"
  ]
}

# Retrieve the current AWS account, region and partition.
data "aws_caller_identity" "github_deploy" {}

data "aws_region" "github_deploy" {}

data "aws_partition" "github_deploy" {}

# Create the GitHub Actions deployment role independently of the dev stack.
module "github_deploy_role" {
  source = "../modules/github-deploy-role"

  github_oidc_provider_arn = aws_iam_openid_connect_provider.github.arn

  # Restrict ECR publishing to the three application repositories.
  ecr_repository_arns = [
    for service in local.github_deploy_services :
    "arn:${data.aws_partition.github_deploy.partition}:ecr:${data.aws_region.github_deploy.region}:${data.aws_caller_identity.github_deploy.account_id}:repository/${local.github_deploy_project_name}-${local.github_deploy_environment}-${service}"
  ]

  # Restrict ECS deployments to services in the approved cluster.
  ecs_service_arns = [
    for service in local.github_deploy_services :
    "arn:${data.aws_partition.github_deploy.partition}:ecs:${data.aws_region.github_deploy.region}:${data.aws_caller_identity.github_deploy.account_id}:service/${local.github_deploy_name_prefix}-cluster/${local.github_deploy_name_prefix}-${service}"
  ]

  # Restrict iam:PassRole to approved execution and task roles.
  ecs_pass_role_arns = concat(
    [
      "arn:${data.aws_partition.github_deploy.partition}:iam::${data.aws_caller_identity.github_deploy.account_id}:role/${local.github_deploy_project_name}-${local.github_deploy_environment}-ecs-execution"
    ],
    [
      for service in local.github_deploy_services :
      "arn:${data.aws_partition.github_deploy.partition}:iam::${data.aws_caller_identity.github_deploy.account_id}:role/${local.github_deploy_project_name}-${local.github_deploy_environment}-${service}-task"
    ]
  )

  # Restrict task-definition registration to approved families.
  ecs_task_definition_families = [
    for service in local.github_deploy_services :
    "${local.github_deploy_name_prefix}-${service}"
  ]
}
