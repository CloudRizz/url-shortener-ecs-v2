# ECS task execution role trust policy.
# Only ECS tasks can assume this role.
data "aws_iam_policy_document" "ecs_assume_role" {
  statement {
    effect = "Allow"

    actions = [
      "sts:AssumeRole"
    ]

    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

# Shared ECS execution role.
# Used by the ECS agent, not application code.
resource "aws_iam_role" "ecs_execution" {
  name               = "${var.project_name}-${var.environment}-ecs-execution"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume_role.json
}

# AWS-managed ECS execution permissions.
# Includes ECR image pulls and CloudWatch Logs delivery.
resource "aws_iam_role_policy_attachment" "ecs_execution" {
  role       = aws_iam_role.ecs_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

# Optional permissions to retrieve explicitly approved secrets.
data "aws_iam_policy_document" "execution_secrets" {
  count = length(var.execution_secret_arns) > 0 ? 1 : 0

  statement {
    effect = "Allow"

    actions = [
      "secretsmanager:GetSecretValue"
    ]

    resources = var.execution_secret_arns
  }
}

resource "aws_iam_role_policy" "execution_secrets" {
  count = length(var.execution_secret_arns) > 0 ? 1 : 0

  name   = "${var.project_name}-${var.environment}-execution-secrets"
  role   = aws_iam_role.ecs_execution.id
  policy = data.aws_iam_policy_document.execution_secrets[0].json
}

# API task role.
resource "aws_iam_role" "api" {
  name               = "${var.project_name}-${var.environment}-api-task"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume_role.json
}

# Allow the API to publish messages to the main SQS queue.
data "aws_iam_policy_document" "api_sqs" {
  statement {
    effect = "Allow"

    actions = [
      "sqs:SendMessage"
    ]

    resources = [var.sqs_queue_arn]
  }
}

resource "aws_iam_role_policy" "api_sqs" {
  name   = "${var.project_name}-${var.environment}-api-sqs"
  role   = aws_iam_role.api.id
  policy = data.aws_iam_policy_document.api_sqs.json
}

# Worker task role.
resource "aws_iam_role" "worker" {
  name               = "${var.project_name}-${var.environment}-worker-task"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume_role.json
}

# Allow the worker to receive, acknowledge and inspect queue messages.
data "aws_iam_policy_document" "worker_sqs" {
  statement {
    effect = "Allow"

    actions = [
      "sqs:ReceiveMessage",
      "sqs:DeleteMessage",
      "sqs:ChangeMessageVisibility",
      "sqs:GetQueueAttributes",
      "sqs:GetQueueUrl"
    ]

    resources = [var.sqs_queue_arn]
  }
}

resource "aws_iam_role_policy" "worker_sqs" {
  name   = "${var.project_name}-${var.environment}-worker-sqs"
  role   = aws_iam_role.worker.id
  policy = data.aws_iam_policy_document.worker_sqs.json
}

# Dashboard task role.
# No additional IAM policies are attached.
resource "aws_iam_role" "dashboard" {
  name               = "${var.project_name}-${var.environment}-dashboard-task"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume_role.json
}
