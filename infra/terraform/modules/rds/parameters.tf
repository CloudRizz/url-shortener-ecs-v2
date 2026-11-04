# Configure PostgreSQL logging without capturing every SQL statement.
resource "aws_db_parameter_group" "postgres" {
  name   = "${var.name_prefix}-postgres-parameters"
  family = "postgres${split(".", var.engine_version)[0]}"

  # Avoid logging every SQL statement, which may expose sensitive values.
  parameter {
    name  = "log_statement"
    value = "none"
  }

  # Log SQL statements that take at least one second to complete.
  parameter {
    name  = "log_min_duration_statement"
    value = "1000"
  }

  tags = {
    Name = "${var.name_prefix}-postgres-parameters"
  }
}
