# ECS task execution role ARN.
# Used by ECS to pull images, publish logs and retrieve approved secrets.
output "ecs_execution_role_arn" {
  description = "ARN of the shared ECS task execution role"
  value       = aws_iam_role.ecs_execution.arn
}

# API application task role ARN.
# Allows the Python API to publish messages to SQS.
output "api_task_role_arn" {
  description = "ARN of the API ECS task role"
  value       = aws_iam_role.api.arn
}

# Worker application task role ARN.
# Allows the Go worker to consume messages from SQS.
output "worker_task_role_arn" {
  description = "ARN of the worker ECS task role"
  value       = aws_iam_role.worker.arn
}

# Dashboard application task role ARN.
# No application-specific AWS permissions are attached.
output "dashboard_task_role_arn" {
  description = "ARN of the dashboard ECS task role"
  value       = aws_iam_role.dashboard.arn
}

output "database_init_execution_role_arn" {
  description = "Execution role for the one-off database initialisation task"
  value       = aws_iam_role.database_init_execution.arn

  depends_on = [
    aws_iam_role_policy_attachment.database_init_execution,
    aws_iam_role_policy.database_init_master_secret
  ]
}

output "database_init_task_role_arn" {
  description = "Application task role for database initialisation"
  value       = aws_iam_role.database_init_task.arn

  depends_on = [
    aws_iam_role_policy.database_init_application_secrets
  ]
}
