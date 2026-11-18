# Short project/environment prefix for AWS resource names.
variable "name_prefix" {
  description = "Resource naming prefix, such as urlsv2-dev"
  type        = string
}

# Container Insights is optional because enhanced monitoring
# can introduce additional CloudWatch costs.
variable "enable_container_insights" {
  description = "Whether to enable ECS Container Insights"
  type        = bool
  default     = false
}

# IAM execution role used by ECS Fargate to pull
# container images from ECR and send logs to CloudWatch.
variable "execution_role_arn" {
  description = "IAM role ARN used by the ECS task execution agent"
  type        = string
}

# Application-specific IAM roles.
# Each service receives only the permissions it needs.

variable "api_task_role_arn" {
  description = "IAM task role ARN for the Python API"
  type        = string
}

variable "worker_task_role_arn" {
  description = "IAM task role ARN for the Go SQS worker"
  type        = string
}

variable "dashboard_task_role_arn" {
  description = "IAM task role ARN for the Go dashboard"
  type        = string
}

# ECR container image references.
# Use immutable image tags or image digests for deployments.

variable "api_image" {
  description = "Container image URI for the Python API"
  type        = string
}

variable "worker_image" {
  description = "Container image URI for the Go SQS worker"
  type        = string
}

variable "dashboard_image" {
  description = "Container image URI for the Go dashboard"
  type        = string
}

# Initial Fargate resource allocations.
# Each service runs as a separate task.

variable "task_cpu" {
  description = "CPU units allocated to each Fargate task"
  type        = number
  default     = 256

  validation {
    condition     = var.task_cpu == 256 || var.task_cpu == 512 || var.task_cpu == 1024
    error_message = "Task CPU must be 256, 512 or 1024 units."
  }
}

variable "task_memory" {
  description = "Memory in MiB allocated to each Fargate task"
  type        = number
  default     = 512

  validation {
    condition = (
      (var.task_cpu == 256 && contains([512, 1024, 2048], var.task_memory)) ||
      (var.task_cpu == 512 && var.task_memory >= 1024 && var.task_memory <= 4096 && var.task_memory % 1024 == 0) ||
      (var.task_cpu == 1024 && var.task_memory >= 2048 && var.task_memory <= 8192 && var.task_memory % 1024 == 0)
    )
    error_message = "Memory must be a supported Fargate CPU/memory combination."
  }
}

# VPC where the ECS services will run.
variable "vpc_id" {
  description = "VPC ID for ECS networking"
  type        = string
}

# Private subnets across two Availability Zones.
# ECS tasks will not receive public IP addresses.
variable "private_subnet_ids" {
  description = "Private subnet IDs for ECS Fargate tasks"
  type        = list(string)

  validation {
    condition     = length(var.private_subnet_ids) >= 2
    error_message = "At least two private subnets are required."
  }
}

# ALB security group.
# Only the API and dashboard should accept inbound
# application traffic from the load balancer.
variable "alb_security_group_id" {
  description = "Security group ID of the Application Load Balancer"
  type        = string
}

# ALB target groups for the two HTTP services.
# The worker does not require a target group.
variable "api_target_group_arn" {
  description = "ALB target group ARN for the Python API"
  type        = string
}

variable "dashboard_target_group_arn" {
  description = "ALB target group ARN for the Go dashboard"
  type        = string
}

# VPC address range used to restrict outbound HTTPS traffic.
variable "vpc_cidr" {
  description = "CIDR block of the application VPC"
  type        = string
}

# Retention period for ECS application logs.
# Development uses 7 days; production can use 365 days.
variable "log_retention_days" {
  description = "Number of days to retain ECS application logs"
  type        = number
  default     = 7

  validation {
    condition = contains(
      [1, 3, 5, 7, 14, 30, 60, 90, 365],
      var.log_retention_days
    )
    error_message = "Choose a supported CloudWatch Logs retention period."
  }
}

# Number of Python API tasks to run.
# Zero avoids Fargate compute charges until testing.
variable "api_desired_count" {
  description = "Desired number of running API tasks"
  type        = number
  default     = 0

  validation {
    condition     = var.api_desired_count >= 0 && var.api_desired_count <= 10
    error_message = "API desired count must be between 0 and 10."
  }
}

# Number of Go worker tasks to run.
# Default to zero to avoid Fargate compute charges.
variable "worker_desired_count" {
  description = "Desired number of running worker tasks"
  type        = number
  default     = 0

  validation {
    condition     = var.worker_desired_count >= 0 && var.worker_desired_count <= 10
    error_message = "Worker desired count must be between 0 and 10."
  }
}

# Number of Go dashboard tasks to run.
# Default to zero to avoid Fargate compute charges.
variable "dashboard_desired_count" {
  description = "Desired number of running dashboard tasks"
  type        = number
  default     = 0

  validation {
    condition     = var.dashboard_desired_count >= 0 && var.dashboard_desired_count <= 10
    error_message = "Dashboard desired count must be between 0 and 10."
  }
}

# RDS security group used to restrict outbound PostgreSQL connections.
variable "rds_security_group_id" {
  description = "Security group ID attached to RDS PostgreSQL."
  type        = string
}


# Redis security group for API cache access.
variable "redis_security_group_id" {
  description = "Security group ID of the Redis cache."
  type        = string
}

# Secrets Manager ARN for dashboard authentication.
# The secret value must never be stored in Terraform.

variable "dashboard_api_key_secret_arn" {
  description = "ARN of the Secrets Manager secret containing the dashboard API key"
  type        = string
  default     = null
  nullable    = true
}

# Database connection strings are stored in AWS Secrets Manager.
# Only secret ARNs are passed through Terraform, never passwords.

variable "api_database_secret_arn" {
  description = "Secrets Manager ARN containing the API DATABASE_URL"
  type        = string
  default     = null
}

variable "worker_database_secret_arn" {
  description = "Secrets Manager ARN containing the worker DATABASE_URL"
  type        = string
  default     = null
}

variable "dashboard_database_secret_arn" {
  description = "Secrets Manager ARN containing the dashboard read-only DATABASE_URL"
  type        = string
  default     = null
}

variable "redis_url" {
  description = "TLS Redis connection URL for the API."
  type        = string
}
variable "sqs_queue_url" {
  description = "SQS queue URL used by the API and worker."
  type        = string
}

# Accept the Redis authentication secret ARN for secure ECS injection.
variable "redis_auth_secret_arn" {
  description = "Secrets Manager ARN containing the Redis authentication token."
  type        = string
  default     = null
}

variable "api_base_url" {
  description = "Public base URL used to generate shortened links"
  type        = string
}
