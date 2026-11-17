variable "project_name" {
  description = "Project identifier"
  type        = string
}

variable "environment" {
  description = "Deployment environment"
  type        = string
}

variable "name_prefix" {
  description = "Prefix for ECS and CloudWatch resources"
  type        = string
}

variable "aws_region" {
  description = "AWS deployment region"
  type        = string
}

variable "image_repository_url" {
  description = "ECR repository URL for database initialisation"
  type        = string
}

variable "image_tag" {
  description = "Initial database image tag; replaced during deployment"
  type        = string
  default     = "bootstrap"
}

variable "database_host" {
  description = "RDS hostname without port"
  type        = string
}

variable "database_port" {
  description = "RDS PostgreSQL port"
  type        = number
}

variable "database_name" {
  description = "Application database name"
  type        = string
}

variable "master_secret_arn" {
  description = "AWS-managed RDS administrator secret ARN"
  type        = string
}

variable "application_secret_arns" {
  description = "Secrets for database URLs and dashboard API key"
  type        = map(string)
}

variable "execution_role_arn" {
  description = "ECS task execution IAM role ARN"
  type        = string
}

variable "task_role_arn" {
  description = "Database initialisation IAM task role ARN"
  type        = string
}

variable "task_cpu" {
  description = "Fargate task CPU units"
  type        = number
  default     = 256
}

variable "task_memory" {
  description = "Fargate task memory in MiB"
  type        = number
  default     = 512
}

variable "log_retention_days" {
  description = "CloudWatch log retention"
  type        = number
  default     = 7
}


variable "vpc_id" {
  description = "VPC containing the database initialisation task"
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR for private endpoint connectivity"
  type        = string
}

variable "rds_security_group_id" {
  description = "Security group protecting RDS PostgreSQL"
  type        = string
}
