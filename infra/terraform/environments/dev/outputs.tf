output "ecs_cluster_name" {
  description = "ECS cluster name for application and migration tasks."
  value       = module.ecs.cluster_name
}
