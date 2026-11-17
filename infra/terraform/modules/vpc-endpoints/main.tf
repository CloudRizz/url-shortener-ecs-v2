# Security group shared by our interface VPC endpoints
resource "aws_security_group" "endpoints" {
  name        = "${var.project_name}-${var.environment}-vpce-sg"
  description = "Allow HTTPS access to private AWS service endpoints"
  vpc_id      = var.vpc_id

  # No ingress rules are defined here.
  # A separate rule below explicitly permits HTTPS from our VPC.

  tags = {
    Name = "${var.project_name}-${var.environment}-vpce-sg"
  }
}

# Allow resources within our VPC to connect to endpoints over HTTPS
resource "aws_vpc_security_group_ingress_rule" "https" {
  security_group_id = aws_security_group.endpoints.id

  description = "HTTPS from application VPC"
  cidr_ipv4   = var.vpc_cidr
  from_port   = 443
  to_port     = 443
  ip_protocol = "tcp"
}

# S3 Gateway endpoint provides private connectivity to Amazon S3.
# Unlike interface endpoints, gateway endpoints have no hourly charge.
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = var.vpc_id
  service_name      = "com.amazonaws.${var.aws_region}.s3"
  vpc_endpoint_type = "Gateway"

  # Add the S3 prefix-list route to both private route tables.
  # This allows ECS tasks to reach S3 without a NAT Gateway.
  route_table_ids = var.private_route_table_ids

  tags = {
    Name = "${var.project_name}-${var.environment}-s3-vpce"
  }
}

# ECR API endpoint allows ECS tasks to authenticate with ECR
# and communicate with the ECR control-plane API.
resource "aws_vpc_endpoint" "ecr_api" {
  vpc_id              = var.vpc_id
  service_name        = "com.amazonaws.${var.aws_region}.ecr.api"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = var.private_subnet_ids
  security_group_ids  = [aws_security_group.endpoints.id]
  private_dns_enabled = true

  tags = {
    Name = "${var.project_name}-${var.environment}-ecr-api-vpce"
  }
}

# ECR Docker endpoint allows private ECS tasks to communicate
# with the ECR Docker Registry API when pulling container images.
resource "aws_vpc_endpoint" "ecr_dkr" {
  vpc_id              = var.vpc_id
  service_name        = "com.amazonaws.${var.aws_region}.ecr.dkr"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = var.private_subnet_ids
  security_group_ids  = [aws_security_group.endpoints.id]
  private_dns_enabled = true

  tags = {
    Name = "${var.project_name}-${var.environment}-ecr-dkr-vpce"
  }
}

# CloudWatch Logs interface endpoint allows ECS Fargate tasks
# to deliver container logs privately using the awslogs driver.
resource "aws_vpc_endpoint" "cloudwatch_logs" {
  vpc_id              = var.vpc_id
  service_name        = "com.amazonaws.${var.aws_region}.logs"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = var.private_subnet_ids
  security_group_ids  = [aws_security_group.endpoints.id]
  private_dns_enabled = true

  tags = {
    Name = "${var.project_name}-${var.environment}-logs-vpce"
  }
}

# SQS interface endpoint allows our private ECS services to
# publish and consume messages without public internet access.
#
# Python API -> SQS: publishes click events.
# Go Worker  -> SQS: receives, processes and deletes messages.
resource "aws_vpc_endpoint" "sqs" {
  vpc_id              = var.vpc_id
  service_name        = "com.amazonaws.${var.aws_region}.sqs"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = var.private_subnet_ids
  security_group_ids  = [aws_security_group.endpoints.id]
  private_dns_enabled = true

  tags = {
    Name = "${var.project_name}-${var.environment}-sqs-vpce"
  }
}

# Secrets Manager interface endpoint allows ECS tasks to retrieve
# application secrets without requiring public internet access.
#
# ECS can inject secrets into containers during task startup.
# Applications can also retrieve secrets at runtime when permitted.
resource "aws_vpc_endpoint" "secrets_manager" {
  vpc_id              = var.vpc_id
  service_name        = "com.amazonaws.${var.aws_region}.secretsmanager"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = var.private_subnet_ids
  security_group_ids  = [aws_security_group.endpoints.id]
  private_dns_enabled = true

  tags = {
    Name = "${var.project_name}-${var.environment}-secretsmanager-vpce"
  }
}
