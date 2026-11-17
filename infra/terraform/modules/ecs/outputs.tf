# ============================================================
# ECS - Security Group Outputs
# ============================================================

# Export the API security group for PostgreSQL access.
output "api_security_group_id" {
  description = "Security group ID for API ECS tasks."
  value       = aws_security_group.services["api"].id
}

# Export the worker security group for PostgreSQL access.
output "worker_security_group_id" {
  description = "Security group ID for worker ECS tasks."
  value       = aws_security_group.services["worker"].id
}

# Export the dashboard security group for future networking integrations.
output "dashboard_security_group_id" {
  description = "Security group ID for dashboard ECS tasks."
  value       = aws_security_group.services["dashboard"].id
}

# ECS cluster name for deployments and one-off tasks.
output "cluster_name" {
  description = "Name of the ECS Fargate cluster."
  value       = aws_ecs_cluster.main.name
}

# ============================================================
# ECS - Deployment Outputs
# ============================================================

# Export ECS service names for GitHub Actions deployments.
# Using a map keeps the deployment workflow DRY.
output "service_names" {
  description = "ECS service names keyed by application service"

  value = {
    api       = aws_ecs_service.api.name
    worker    = aws_ecs_service.worker.name
    dashboard = aws_ecs_service.dashboard.name
  }
}

# Export ECS service ARNs for least-privilege deployment permissions.
output "service_arns" {
  description = "ECS service ARNs keyed by application service"

  value = {
    api       = aws_ecs_service.api.id
    worker    = aws_ecs_service.worker.id
    dashboard = aws_ecs_service.dashboard.id
  }
}

# Export task-definition families for least-privilege IAM policies.
output "task_definition_families" {
  description = "ECS task-definition family names keyed by application service"

  value = {
    api       = aws_ecs_task_definition.api.family
    worker    = aws_ecs_task_definition.worker.family
    dashboard = aws_ecs_task_definition.dashboard.family
  }
}