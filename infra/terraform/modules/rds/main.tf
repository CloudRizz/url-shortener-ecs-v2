# ============================================================
# 1. RDS Subnet Group
# ============================================================

# Restrict PostgreSQL placement to private subnets across two Availability Zones.
resource "aws_db_subnet_group" "main" {
  name       = "${var.name_prefix}-db-subnets"
  subnet_ids = var.private_subnet_ids

  tags = {
    Name = "${var.name_prefix}-db-subnets"
  }
}

# ============================================================
# 2. RDS Security Group
# ============================================================

# Create a dedicated security group for PostgreSQL.
resource "aws_security_group" "postgres" {
  name        = "${var.name_prefix}-postgres-sg"
  description = "Security group for RDS PostgreSQL"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.name_prefix}-postgres-sg"
  }
}

# Allow PostgreSQL access only from authorised ECS task security groups.
resource "aws_vpc_security_group_ingress_rule" "postgres" {
  for_each = var.allowed_security_group_ids

  security_group_id            = aws_security_group.postgres.id
  referenced_security_group_id = each.value

  description = "Allow PostgreSQL from authorised ECS tasks"

  ip_protocol = "tcp"
  from_port   = 5432
  to_port     = 5432
}

# ============================================================
# 3. RDS PostgreSQL Instance
# ============================================================

# Create an encrypted PostgreSQL 16 database in private subnets.
resource "aws_db_instance" "postgres" {
  # checkov:skip=CKV_AWS_118:Enhanced monitoring disabled to control temporary development costs.
  # checkov:skip=CKV_AWS_353:Performance Insights disabled for the cost-controlled development environment.
  # checkov:skip=CKV_AWS_161:Development application uses Secrets Manager database credentials rather than IAM database authentication.
  identifier = "${var.name_prefix}-postgres"

  engine         = "postgres"
  engine_version = var.engine_version
  instance_class = var.instance_class

  # Apply our custom PostgreSQL logging settings.
  parameter_group_name = aws_db_parameter_group.postgres.name

  # Apply eligible PostgreSQL minor-version upgrades during maintenance windows.
  auto_minor_version_upgrade = true

  # Export PostgreSQL errors and engine upgrade logs to CloudWatch.
  enabled_cloudwatch_logs_exports = ["postgresql", "upgrade"]

  # Create CloudWatch log groups before enabling database log exports.
  depends_on = [aws_cloudwatch_log_group.postgres]

  allocated_storage = var.allocated_storage
  storage_type      = "gp3"
  storage_encrypted = true

  db_name  = var.database_name
  username = var.master_username

  # Let AWS manage the master password in Secrets Manager.
  manage_master_user_password = true

  # Keep PostgreSQL private and restrict access to its security group.
  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.postgres.id]
  publicly_accessible    = false
  port                   = 5432

  # Use Single-AZ for development and retain automated backups.
  multi_az                = var.multi_az
  backup_retention_period = var.backup_retention_period
  copy_tags_to_snapshot   = true

  # Protect against accidental deletion.
  deletion_protection       = var.deletion_protection
  skip_final_snapshot       = var.skip_final_snapshot
  final_snapshot_identifier = var.skip_final_snapshot ? null : "${var.name_prefix}-postgres-final"

  # Disable unnecessary development monitoring features.
  performance_insights_enabled = false
  monitoring_interval          = 0

  # Apply database modifications during the next maintenance window.
  apply_immediately = false

  tags = {
    Name = "${var.name_prefix}-postgres"
  }
}

# ============================================================
# 4. RDS CloudWatch Logs
# ============================================================

# Retain PostgreSQL and upgrade logs for seven days.
resource "aws_cloudwatch_log_group" "postgres" {
  # checkov:skip=CKV_AWS_158:CloudWatch default encryption is used in cost-controlled development; customer-managed KMS is a production hardening option.
  # checkov:skip=CKV_AWS_338:Seven-day log retention is intentional for the temporary development environment.

  for_each = toset(["postgresql", "upgrade"])

  name              = "/aws/rds/instance/${var.name_prefix}-postgres/${each.key}"
  retention_in_days = var.log_retention_days

  tags = {
    Name = "${var.name_prefix}-${each.key}-logs"
  }
}
