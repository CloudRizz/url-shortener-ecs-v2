# ============================================================
# Database Initialisation - One-off ECS Fargate Task
# ============================================================

resource "aws_cloudwatch_log_group" "database_init" {
  # checkov:skip=CKV_AWS_158:CloudWatch default encryption is used in cost-controlled development; customer-managed KMS is a production hardening option.
  # checkov:skip=CKV_AWS_338:Seven-day log retention is intentional for the temporary development environment.
  name              = "/ecs/${var.name_prefix}/database-init"
  retention_in_days = var.log_retention_days

  tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}

resource "aws_ecs_task_definition" "database_init" {
  family                   = "${var.name_prefix}-database-init"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"

  cpu    = tostring(var.task_cpu)
  memory = tostring(var.task_memory)

  execution_role_arn = var.execution_role_arn
  task_role_arn      = var.task_role_arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([
    {
      name      = "database-init"
      image     = "${var.image_repository_url}:${var.image_tag}"
      essential = true

      # Prevent writes to the container root filesystem.
      readonlyRootFilesystem = true

      environment = [
        {
          name  = "PGHOST"
          value = var.database_host
        },
        {
          name  = "PGPORT"
          value = tostring(var.database_port)
        },
        {
          name  = "PGDATABASE"
          value = var.database_name
        },
        {
          name  = "PGSSLMODE"
          value = "verify-full"
        },
        {
          name  = "PGSSLROOTCERT"
          value = "/etc/ssl/certs/rds-ca-bundle.pem"
        },
        {
          name  = "PROVISION_APPLICATION_CREDENTIALS"
          value = "true"
        },
        {
          name  = "API_DATABASE_SECRET_ARN"
          value = var.application_secret_arns["api"]
        },
        {
          name  = "WORKER_DATABASE_SECRET_ARN"
          value = var.application_secret_arns["worker"]
        },
        {
          name  = "DASHBOARD_DATABASE_SECRET_ARN"
          value = var.application_secret_arns["dashboard"]
        },
        {
          name  = "DASHBOARD_API_KEY_SECRET_ARN"
          value = var.application_secret_arns["api_key"]
        }
      ]

      secrets = [
        {
          name      = "PGUSER"
          valueFrom = "${var.master_secret_arn}:username::"
        },
        {
          name      = "PGPASSWORD"
          valueFrom = "${var.master_secret_arn}:password::"
        }
      ]

      logConfiguration = {
        logDriver = "awslogs"

        options = {
          awslogs-group         = aws_cloudwatch_log_group.database_init.name
          awslogs-region        = var.aws_region
          awslogs-stream-prefix = "ecs"
        }
      }
    }
  ])


  tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}


# ============================================================
# Database Initialisation - Private Networking
# ============================================================

resource "aws_security_group" "database_init" {
  # checkov:skip=CKV2_AWS_5:Security group is attached at runtime when the one-off ECS Fargate task is launched.
  name        = "${var.name_prefix}-database-init-sg"
  description = "Security group for one-off database initialisation"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.name_prefix}-database-init-sg"
  }
}

# Private HTTPS access to AWS interface endpoints.
resource "aws_vpc_security_group_egress_rule" "https" {
  security_group_id = aws_security_group.database_init.id

  description = "HTTPS to private AWS service endpoints"

  cidr_ipv4   = var.vpc_cidr
  ip_protocol = "tcp"
  from_port   = 443
  to_port     = 443
}

# ECR image layers are downloaded through the S3 gateway endpoint.
data "aws_prefix_list" "s3" {
  name = "com.amazonaws.${var.aws_region}.s3"
}

resource "aws_vpc_security_group_egress_rule" "s3" {
  security_group_id = aws_security_group.database_init.id

  description    = "HTTPS to S3 gateway endpoint"
  prefix_list_id = data.aws_prefix_list.s3.id

  ip_protocol = "tcp"
  from_port   = 443
  to_port     = 443
}

# Restrict database traffic to the RDS security group.
resource "aws_vpc_security_group_egress_rule" "postgres" {
  security_group_id = aws_security_group.database_init.id

  description                  = "PostgreSQL access to RDS"
  referenced_security_group_id = var.rds_security_group_id

  ip_protocol = "tcp"
  from_port   = 5432
  to_port     = 5432
}
