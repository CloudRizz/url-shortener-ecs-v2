# GitHub Actions - AWS Identity Data Sources

# Retrieve AWS account information for least-privilege IAM policies.
data "aws_caller_identity" "current" {}

# Retrieve the current AWS region.
data "aws_region" "current" {}

# Support the current AWS partition without hardcoding it.
data "aws_partition" "current" {}


# GitHub Actions - ECR Publishing Permissions

# Define permissions for authenticating to ECR and publishing container images.
data "aws_iam_policy_document" "ecr_push" {

  # ECR authentication requires a registry-level permission.
  statement {
    sid    = "ECRAuthentication"
    effect = "Allow"

    actions = [
      "ecr:GetAuthorizationToken"
    ]

    resources = ["*"]
  }

  # Restrict image publishing to approved application repositories.
  statement {
    sid    = "ECRImagePublishing"
    effect = "Allow"

    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:InitiateLayerUpload",
      "ecr:UploadLayerPart",
      "ecr:CompleteLayerUpload",
      "ecr:PutImage",
      "ecr:BatchGetImage",
      "ecr:DescribeRepositories",
      "ecr:DescribeImages"
    ]

    resources = var.ecr_repository_arns
  }
}

# Attach ECR publishing permissions to the GitHub deployment role.
resource "aws_iam_role_policy" "ecr_push" {
  name = "github-actions-ecr-push"

  role   = aws_iam_role.github_deploy.id
  policy = data.aws_iam_policy_document.ecr_push.json
}


# GitHub Actions - ECS Deployment Permissions

# Define permissions for registering task revisions and updating ECS services.
data "aws_iam_policy_document" "ecs_deploy" {

  # Register task-definition revisions only for approved application families.
  statement {
    sid    = "RegisterApprovedTaskDefinitions"
    effect = "Allow"

    actions = [
      "ecs:RegisterTaskDefinition"
    ]

    resources = [
      for family in var.ecs_task_definition_families :
      "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:task-definition/${family}:*"
    ]
  }

  # Run the database-init task only in the approved ECS cluster.
  statement {
    sid     = "RunDatabaseInit"
    effect  = "Allow"
    actions = ["ecs:RunTask"]

    resources = [
      "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:task-definition/urlsv2-dev-database-init:*"
    ]

    condition {
      test     = "ArnEquals"
      variable = "ecs:cluster"

      values = [
        "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:cluster/urlsv2-dev-cluster"
      ]
    }
  }

  # Inspect database-init tasks to verify successful completion.
  statement {
    sid     = "DescribeDatabaseInitTasks"
    effect  = "Allow"
    actions = ["ecs:DescribeTasks"]

    resources = [
      "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:task/urlsv2-dev-cluster/*"
    ]
  }

  # Discover the existing database-init security group.
  statement {
    sid       = "DescribeNetworkSecurityGroups"
    effect    = "Allow"
    actions   = ["ec2:DescribeSecurityGroups"]
    resources = ["*"]
  }


  # Update approved ECS services using approved task definitions only.
  statement {
    sid    = "UpdateApprovedServices"
    effect = "Allow"

    actions = [
      "ecs:UpdateService"
    ]

    resources = var.ecs_service_arns

    condition {
      test     = "ArnLike"
      variable = "ecs:task-definition"

      values = [
        for family in var.ecs_service_task_definition_families :
        "arn:${data.aws_partition.current.partition}:ecs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:task-definition/${family}:*"
      ]
    }
  }

  # Allow deployment monitoring for approved ECS services.
  statement {
    sid    = "DescribeApprovedServices"
    effect = "Allow"

    actions = [
      "ecs:DescribeServices"
    ]

    resources = var.ecs_service_arns
  }

  # Read existing task definitions to preserve container configuration.
  statement {
    sid    = "ReadTaskDefinitions"
    effect = "Allow"

    actions = [
      "ecs:DescribeTaskDefinition"
    ]

    resources = ["*"]
  }
}

# Attach ECS deployment permissions to the GitHub deployment role.
resource "aws_iam_role_policy" "ecs_deploy" {
  name = "github-actions-ecs-deploy"

  role   = aws_iam_role.github_deploy.id
  policy = data.aws_iam_policy_document.ecs_deploy.json
}


# GitHub Actions - Restricted ECS PassRole Permissions

# Define permissions to pass only approved IAM roles to ECS tasks.
data "aws_iam_policy_document" "ecs_pass_role" {

  statement {
    sid    = "PassApprovedECSTaskRoles"
    effect = "Allow"

    actions = [
      "iam:PassRole"
    ]

    # Restrict permissions to existing ECS execution and application roles.
    resources = var.ecs_pass_role_arns

    # Prevent passing these roles to unrelated AWS services.
    condition {
      test     = "StringEquals"
      variable = "iam:PassedToService"

      values = [
        "ecs-tasks.amazonaws.com"
      ]
    }
  }
}

# Attach restricted PassRole permissions to the GitHub deployment role.
resource "aws_iam_role_policy" "ecs_pass_role" {
  name = "github-actions-ecs-pass-role"

  role   = aws_iam_role.github_deploy.id
  policy = data.aws_iam_policy_document.ecs_pass_role.json
}
