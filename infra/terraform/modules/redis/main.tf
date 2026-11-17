
# ============================================================
# 1. Redis Subnet Group
# ============================================================

# Place Redis in private subnets.
resource "aws_elasticache_subnet_group" "redis" {
  name       = "${var.name_prefix}-redis-subnets"
  subnet_ids = var.private_subnet_ids

  tags = {
    Name = "${var.name_prefix}-redis-subnets"
  }
}


# ============================================================
# 2. Redis Security Group
# ============================================================

# Create a dedicated security group for Redis.
resource "aws_security_group" "redis" {
  name        = "${var.name_prefix}-redis-sg"
  description = "Security group for Redis"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.name_prefix}-redis-sg"
  }
}

# Allow Redis connections from the API only.
resource "aws_vpc_security_group_ingress_rule" "redis" {
  security_group_id            = aws_security_group.redis.id
  referenced_security_group_id = var.allowed_security_group_id

  description = "Allow Redis from API ECS tasks"

  ip_protocol = "tcp"
  from_port   = var.port
  to_port     = var.port
}


# ============================================================
# 3. ElastiCache Redis
# ============================================================

# Deploy one encrypted Redis node without replicas.
resource "aws_elasticache_replication_group" "redis" {
  # checkov:skip=CKV_AWS_31:Redis authentication uses auth_token_wo with TLS to avoid storing the token in Terraform state.
  # checkov:skip=CKV_AWS_191:Redis uses AWS-managed encryption for cost-controlled development; customer-managed KMS is a production option.
  # checkov:skip=CKV2_AWS_50:Single-node Redis is intentional for development; Multi-AZ failover is a production availability requirement.
  replication_group_id = "${var.name_prefix}-redis"
  description          = "Redis cache for URL Shortener API"

  engine         = "redis"
  engine_version = var.engine_version
  node_type      = var.node_type
  port           = var.port

  num_cache_clusters         = 1
  automatic_failover_enabled = false
  multi_az_enabled           = false

  subnet_group_name  = aws_elasticache_subnet_group.redis.name
  security_group_ids = [aws_security_group.redis.id]

  at_rest_encryption_enabled = true
  transit_encryption_enabled = true

  # Require Redis authentication without storing the password in Terraform state.
  auth_token_wo         = var.auth_token
  auth_token_wo_version = var.auth_token_version

  snapshot_retention_limit = 0
  apply_immediately        = false

  tags = {
    Name = "${var.name_prefix}-redis"
  }
}
