# ============================================================
# RDS PostgreSQL - Outputs
# ============================================================

# Export the PostgreSQL endpoint without the port number.
output "endpoint" {
  description = "PostgreSQL database hostname."
  value       = aws_db_instance.postgres.address
}

# Export the PostgreSQL connection port.
output "port" {
  description = "PostgreSQL database port."
  value       = aws_db_instance.postgres.port
}

# Export the initial application database name.
output "database_name" {
  description = "PostgreSQL application database name."
  value       = aws_db_instance.postgres.db_name
}

# Export the RDS security group for ECS networking.
output "security_group_id" {
  description = "Security group ID attached to PostgreSQL."
  value       = aws_security_group.postgres.id
}

# Export the AWS-managed master credential secret ARN.
output "master_secret_arn" {
  description = "Secrets Manager ARN for the RDS master credentials."
  value       = aws_db_instance.postgres.master_user_secret[0].secret_arn
}

# Export the database instance identifier.
output "instance_id" {
  description = "RDS PostgreSQL instance identifier."
  value       = aws_db_instance.postgres.identifier
}
