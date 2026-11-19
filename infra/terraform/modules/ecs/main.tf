
# ============================================================
# 1. Data Sources
# ============================================================

# Retrieve the regional S3 prefix list for private ECR image downloads.
data "aws_prefix_list" "s3" {
  name = "com.amazonaws.eu-west-2.s3"
}


# ============================================================
# 2. ECS Cluster
# ============================================================

# Create the Fargate cluster with optional Container Insights.
# Development environment keeps Container Insights optional to control
# CloudWatch monitoring costs. Application logs remain enabled.

resource "aws_ecs_cluster" "main" {
  # checkov:skip=CKV_AWS_65:Container Insights is optional for cost-controlled development.
  name = "${var.name_prefix}-cluster"

  setting {
    name  = "containerInsights"
    value = var.enable_container_insights ? "enabled" : "disabled"
  }

  tags = {
    Name = "${var.name_prefix}-cluster"
  }
}


# ============================================================
# 3. ECS Security Groups
# ============================================================

# Isolate API, worker and dashboard traffic using dedicated security groups.
resource "aws_security_group" "services" {
  for_each = toset([
    "api",
    "worker",
    "dashboard"
  ])

  name        = "${var.name_prefix}-${each.key}-sg"
  description = "Security group for ${each.key} ECS tasks"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.name_prefix}-${each.key}-sg"
  }
}


# ============================================================
# 4. Security Group - Inbound Rules
# ============================================================

# Allow the ALB to reach the API on TCP port 8080.
resource "aws_vpc_security_group_ingress_rule" "api" {
  security_group_id            = aws_security_group.services["api"].id
  referenced_security_group_id = var.alb_security_group_id

  ip_protocol = "tcp"
  from_port   = 8080
  to_port     = 8080

  description = "Allow API traffic from ALB"
}

# Allow the ALB to reach the dashboard on TCP port 8081.
resource "aws_vpc_security_group_ingress_rule" "dashboard" {
  security_group_id            = aws_security_group.services["dashboard"].id
  referenced_security_group_id = var.alb_security_group_id

  ip_protocol = "tcp"
  from_port   = 8081
  to_port     = 8081

  description = "Allow dashboard traffic from ALB"
}

# The worker requires no inbound rules because it polls SQS.


# ============================================================
# 5. Security Group - HTTPS Egress
# ============================================================

# Allow all ECS services to reach private AWS interface endpoints.
resource "aws_vpc_security_group_egress_rule" "https" {
  for_each = aws_security_group.services

  security_group_id = each.value.id

  cidr_ipv4   = var.vpc_cidr
  ip_protocol = "tcp"
  from_port   = 443
  to_port     = 443

  description = "HTTPS access to private AWS service endpoints"
}


# ============================================================
# 6. Security Group - S3 Egress
# ============================================================

# Allow all ECS services to download ECR image layers through the S3 gateway endpoint.
resource "aws_vpc_security_group_egress_rule" "s3" {
  for_each = aws_security_group.services

  security_group_id = each.value.id

  description = "Allow HTTPS to S3 via Gateway Endpoint"

  ip_protocol = "tcp"
  from_port   = 443
  to_port     = 443

  prefix_list_id = data.aws_prefix_list.s3.id
}


# ============================================================
# 7. Security Group - PostgreSQL Egress
# ============================================================

# Allow API and worker PostgreSQL connections only to the RDS security group.
resource "aws_vpc_security_group_egress_rule" "postgres" {
  for_each = toset(["api", "worker", "dashboard"])

  security_group_id = aws_security_group.services[each.key].id

  description = "Allow PostgreSQL connections to RDS"

  ip_protocol = "tcp"
  from_port   = 5432
  to_port     = 5432

  referenced_security_group_id = var.rds_security_group_id
}



# ============================================================
# 8. Redis Egress
# ============================================================

# Allow API connections only to the Redis security group.
resource "aws_vpc_security_group_egress_rule" "redis" {
  security_group_id            = aws_security_group.services["api"].id
  referenced_security_group_id = var.redis_security_group_id

  description = "Allow API connections to Redis"

  ip_protocol = "tcp"
  from_port   = 6379
  to_port     = 6379
}



# ============================================================
# 9. ECS Task Definition - Python API
# ============================================================

# Define the API container with Fargate, IAM roles and CloudWatch logging.
resource "aws_ecs_task_definition" "api" {
  family                   = "${var.name_prefix}-api"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"

  cpu    = tostring(var.task_cpu)
  memory = tostring(var.task_memory)

  execution_role_arn = var.execution_role_arn
  task_role_arn      = var.api_task_role_arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([
    {
      name      = "api"
      image     = var.api_image
      essential = true
      # Prevent writes to the API container's root filesystem.
      readonlyRootFilesystem = true
      environment = [
        {
          name  = "SQS_QUEUE_URL"
          value = var.sqs_queue_url
        },
        {
          name  = "REDIS_URL"
          value = var.redis_url
        },
        {
          name  = "BASE_URL"
          value = var.api_base_url
        }
      ]

      # Inject database and Redis credentials securely from Secrets Manager.
      secrets = concat(
        var.api_database_secret_arn == null ? [] : [
          {
            name      = "DATABASE_URL"
            valueFrom = var.api_database_secret_arn
          }
        ],
        var.redis_auth_secret_arn == null ? [] : [
          {
            name      = "REDIS_AUTH_TOKEN"
            valueFrom = var.redis_auth_secret_arn
          }
        ]
      )

      portMappings = [
        {
          containerPort = 8080
          protocol      = "tcp"
        }
      ]

      logConfiguration = {
        logDriver = "awslogs"

        options = {
          awslogs-group         = "/ecs/${var.name_prefix}/api"
          awslogs-region        = "eu-west-2"
          awslogs-stream-prefix = "ecs"
        }
      }
    }
  ])

  tags = {
    Name = "${var.name_prefix}-api-task"
  }
}


# ============================================================
# 10. ECS Task Definition - Go SQS Worker
# ============================================================

# Define the background worker without inbound container port mappings.
resource "aws_ecs_task_definition" "worker" {
  family                   = "${var.name_prefix}-worker"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"

  cpu    = tostring(var.task_cpu)
  memory = tostring(var.task_memory)

  execution_role_arn = var.execution_role_arn
  task_role_arn      = var.worker_task_role_arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([
    {
      name      = "worker"
      image     = var.worker_image
      essential = true

      environment = [
        {
          name  = "SQS_QUEUE_URL"
          value = var.sqs_queue_url
        }
      ]

      # Inject the worker's PostgreSQL connection string.
      secrets = var.worker_database_secret_arn == null ? [] : [
        {
          name      = "DATABASE_URL"
          valueFrom = var.worker_database_secret_arn
        }
      ]

      logConfiguration = {
        logDriver = "awslogs"

        options = {
          awslogs-group         = "/ecs/${var.name_prefix}/worker"
          awslogs-region        = "eu-west-2"
          awslogs-stream-prefix = "ecs"
        }
      }
    }
  ])

  tags = {
    Name = "${var.name_prefix}-worker-task"
  }
}


# ============================================================
# 11. ECS Task Definition - Go Dashboard
# ============================================================

# Define the dashboard container with port 8081 and CloudWatch logging.
resource "aws_ecs_task_definition" "dashboard" {
  family                   = "${var.name_prefix}-dashboard"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"

  cpu    = tostring(var.task_cpu)
  memory = tostring(var.task_memory)

  execution_role_arn = var.execution_role_arn
  task_role_arn      = var.dashboard_task_role_arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([
    {
      name      = "dashboard"
      image     = var.dashboard_image
      essential = true


      # Prevent modifications to the container root filesystem
      readonlyRootFilesystem = true

      # Inject dashboard authentication from AWS Secrets Manager.
      # No secret value is stored in Terraform.
      # Inject dashboard authentication and read-only database credentials.
      secrets = concat(
        var.dashboard_api_key_secret_arn == null ? [] : [
          {
            name      = "DASHBOARD_API_KEY"
            valueFrom = var.dashboard_api_key_secret_arn
          }
        ],
        var.dashboard_database_secret_arn == null ? [] : [
          {
            name      = "DATABASE_URL"
            valueFrom = var.dashboard_database_secret_arn
          }
        ]
      )

      portMappings = [
        {
          containerPort = 8081
          protocol      = "tcp"
        }
      ]

      logConfiguration = {
        logDriver = "awslogs"

        options = {
          awslogs-group         = "/ecs/${var.name_prefix}/dashboard"
          awslogs-region        = "eu-west-2"
          awslogs-stream-prefix = "ecs"
        }
      }
    }
  ])

  tags = {
    Name = "${var.name_prefix}-dashboard-task"
  }
}

# ============================================================
# 12. CloudWatch Log Groups
# ============================================================

# Create separate log groups with configurable retention for each service.
resource "aws_cloudwatch_log_group" "services" {
  # checkov:skip=CKV_AWS_158:CloudWatch default encryption is used in cost-controlled development; customer-managed KMS is a production hardening option.
  for_each = toset([
    "api",
    "worker",
    "dashboard"
  ])

  name              = "/ecs/${var.name_prefix}/${each.key}"
  retention_in_days = var.log_retention_days

  tags = {
    Name = "${var.name_prefix}-${each.key}-logs"
  }
}


# ============================================================
# 13. ECS Service - Python API
# ============================================================

# Deploy API tasks privately and register them with the ALB target group.
resource "aws_ecs_service" "api" {
  name            = "${var.name_prefix}-api"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.api.arn

  launch_type   = "FARGATE"
  desired_count = var.api_desired_count

  # Keep existing tasks running while replacements start.
  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200

  # Automatically roll back a failed rolling deployment.
  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  health_check_grace_period_seconds = 60

  network_configuration {
    subnets          = var.private_subnet_ids
    security_groups  = [aws_security_group.services["api"].id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = var.api_target_group_arn
    container_name   = "api"
    container_port   = 8080
  }

  # GitHub Actions owns runtime deployments after Terraform creates the service.
  # Prevent later Terraform applies from resetting the live image or task count.
  # Terraform still manages networking, load balancing and deployment settings.
  lifecycle {
    ignore_changes = [
      task_definition,
      desired_count
    ]
  }

  tags = {
    Name = "${var.name_prefix}-api-service"
  }
}


# ============================================================
# 14. ECS Service - Go SQS Worker
# ============================================================

# Deploy the worker privately without an ALB target group.
resource "aws_ecs_service" "worker" {
  name            = "${var.name_prefix}-worker"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.worker.arn

  launch_type   = "FARGATE"
  desired_count = var.worker_desired_count

  # Keep existing tasks running while replacements start.
  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200

  # Automatically roll back a failed rolling deployment.
  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  network_configuration {
    subnets          = var.private_subnet_ids
    security_groups  = [aws_security_group.services["worker"].id]
    assign_public_ip = false
  }

  # GitHub Actions owns runtime deployments after Terraform creates the service.
  # Prevent later Terraform applies from resetting the live image or task count.
  # Terraform still manages networking, load balancing and deployment settings.
  lifecycle {
    ignore_changes = [
      task_definition,
      desired_count
    ]
  }

  tags = {
    Name = "${var.name_prefix}-worker-service"
  }
}


# ============================================================
# 15. ECS Service - Go Dashboard
# ============================================================

# Deploy dashboard tasks privately and register them with the ALB target group.
resource "aws_ecs_service" "dashboard" {
  name            = "${var.name_prefix}-dashboard"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.dashboard.arn

  launch_type   = "FARGATE"
  desired_count = var.dashboard_desired_count

  # Keep existing tasks running while replacements start.
  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200

  # Automatically roll back a failed rolling deployment.
  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  health_check_grace_period_seconds = 60

  network_configuration {
    subnets          = var.private_subnet_ids
    security_groups  = [aws_security_group.services["dashboard"].id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = var.dashboard_target_group_arn
    container_name   = "dashboard"
    container_port   = 8081
  }

  # GitHub Actions owns runtime deployments after Terraform creates the service.
  # Prevent later Terraform applies from resetting the live image or task count.
  # Terraform still manages networking, load balancing and deployment settings.
  lifecycle {
    ignore_changes = [
      task_definition,
      desired_count
    ]
  }

  tags = {
    Name = "${var.name_prefix}-dashboard-service"
  }
}
