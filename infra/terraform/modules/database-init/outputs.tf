output "task_definition_arn" {
  description = "Database initialisation ECS task definition ARN"
  value       = aws_ecs_task_definition.database_init.arn
}


output "security_group_id" {
  description = "Security group ID for database initialisation"
  value       = aws_security_group.database_init.id
}
