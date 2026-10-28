# ============================================================
# Database Initialisation - Dedicated IAM Roles
# ============================================================

# ECS task execution and application task roles are deliberately
# separate. Only the initialisation task receives these roles.



# ECS agent: image pull, CloudWatch logging and master-secret injection.
resource "aws_iam_role" "database_init_execution" {
  name               = "${var.project_name}-${var.environment}-database-init-execution"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume_role.json
}

resource "aws_iam_role_policy_attachment" "database_init_execution" {
  role       = aws_iam_role.database_init_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role_policy" "database_init_master_secret" {
  name = "${var.project_name}-${var.environment}-database-init-master-secret"
  role = aws_iam_role.database_init_execution.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "secretsmanager:GetSecretValue"
      ]
      Resource = var.database_init_master_secret_arn
    }]
  })
}

# Application code: manage only the four application secrets.
resource "aws_iam_role" "database_init_task" {
  name               = "${var.project_name}-${var.environment}-database-init-task"
  assume_role_policy = data.aws_iam_policy_document.ecs_assume_role.json
}

resource "aws_iam_role_policy" "database_init_application_secrets" {
  name = "${var.project_name}-${var.environment}-database-init-secrets"
  role = aws_iam_role.database_init_task.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "secretsmanager:GetSecretValue",
        "secretsmanager:PutSecretValue"
      ]
      Resource = var.database_init_application_secret_arns
    }]
  })
}
