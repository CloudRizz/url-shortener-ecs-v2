# AWS region used for all development infrastructure
variable "aws_region" {
  description = "AWS region for the development environment"
  type        = string
  default     = "eu-west-2"
}

# CIDR block allocated to the project VPC
variable "vpc_cidr" {
  description = "CIDR range for the VPC"
  type        = string
  default     = "10.20.0.0/16"
}

# Public subnet CIDRs for the internet-facing Application Load Balancer
variable "public_subnet_cidrs" {
  description = "CIDR blocks for public subnets across two Availability Zones"
  type        = list(string)
  default     = ["10.20.1.0/24", "10.20.2.0/24"]
}

# Private subnet CIDRs for ECS tasks and backend services
variable "private_subnet_cidrs" {
  description = "CIDR blocks for private subnets across two Availability Zones"
  type        = list(string)
  default     = ["10.20.11.0/24", "10.20.12.0/24"]
}

# Existing Secrets Manager secret ARN for dashboard authentication.
# This is a reference only; the secret value is never passed to Terraform.
variable "dashboard_api_key_secret_arn" {
  description = "ARN of the dashboard API key secret in AWS Secrets Manager"
  type        = string
  default     = null
  nullable    = true
}

# Secrets Manager ARNs for PostgreSQL connection strings.
# Secret values must never be stored in Terraform.

variable "api_database_secret_arn" {
  description = "ARN of the API PostgreSQL DATABASE_URL secret"
  type        = string
  default     = null
}

variable "worker_database_secret_arn" {
  description = "ARN of the worker PostgreSQL DATABASE_URL secret"
  type        = string
  default     = null
}

variable "dashboard_database_secret_arn" {
  description = "ARN of the dashboard read-only PostgreSQL DATABASE_URL secret"
  type        = string
  default     = null
}