# CIDR range assigned to the VPC
variable "vpc_cidr" {
  description = "IPv4 CIDR block for the VPC"
  type        = string
}

# Project name used for consistent AWS resource naming
variable "project_name" {
  description = "Name of the project"
  type        = string
}

# Deployment environment (e.g., dev, staging, prod)
variable "environment" {
  description = "Deployment environment"
  type        = string
}

# Availability Zones used to distribute infrastructure
variable "availability_zones" {
  description = "Two AWS Availability Zones for subnet placement"
  type        = list(string)
}

# CIDR ranges allocated to public subnets
variable "public_subnet_cidrs" {
  description = "CIDR blocks for the public subnets"
  type        = list(string)
}

# CIDR ranges allocated to private subnets
variable "private_subnet_cidrs" {
  description = "CIDR blocks for the private subnets"
  type        = list(string)
}

# Configurable CloudWatch log retention.
variable "log_retention_days" {
  description = "CloudWatch log retention in days"
  type        = number
  default     = 7

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 365], var.log_retention_days)
    error_message = "Choose a supported CloudWatch Logs retention period."
  }
}
