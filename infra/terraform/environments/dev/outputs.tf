output "ecs_cluster_name" {
  description = "ECS cluster name for application and migration tasks."
  value       = module.ecs.cluster_name
}


output "database_init_task_definition_arn" {
  description = "Database initialisation task definition ARN"
  value       = module.database_init.task_definition_arn
}

# Export ECS service names for GitHub Actions deployments.
output "ecs_service_names" {
  description = "ECS service names keyed by application service"
  value       = module.ecs.service_names
}
