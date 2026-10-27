
# ============================================================
# Redis - Outputs
# ============================================================

# Redis endpoint for application connections.
output "endpoint" {
  description = "Primary Redis endpoint."
  value       = aws_elasticache_replication_group.redis.primary_endpoint_address
}

# Redis connection port.
output "port" {
  description = "Redis connection port."
  value       = aws_elasticache_replication_group.redis.port
}

# Redis security group for ECS networking.
output "security_group_id" {
  description = "Redis security group ID."
  value       = aws_security_group.redis.id
}

# Redis replication group identifier.
output "replication_group_id" {
  description = "Redis replication group ID."
  value       = aws_elasticache_replication_group.redis.id
}
