# Project name used for resource naming.
variable "project_name" {
  description = "Project name used in ALB resource names"
  type        = string
}

# Deployment environment, such as dev or prod.
variable "environment" {
  description = "Deployment environment"
  type        = string
}

# VPC containing the load balancer and ECS services.
variable "vpc_id" {
  description = "VPC ID for the ALB and target groups"
  type        = string
}

# Public subnets across at least two Availability Zones.
variable "public_subnet_ids" {
  description = "Public subnet IDs for the internet-facing ALB"
  type        = list(string)

  validation {
    condition     = length(var.public_subnet_ids) >= 2
    error_message = "The ALB requires at least two public subnets."
  }
}

# ACM certificate used to terminate HTTPS at the ALB.
variable "certificate_arn" {
  description = "ARN of the ACM certificate for HTTPS"
  type        = string
}

# API container listener port.
variable "api_port" {
  description = "Port used by the Python API"
  type        = number
  default     = 8080
}

# Dashboard container listener port.
variable "dashboard_port" {
  description = "Port used by the Go dashboard"
  type        = number
  default     = 8081
}

# API health-check endpoint.
variable "api_health_check_path" {
  description = "Health-check path for the API target group"
  type        = string
  default     = "/healthz"
}

# Dashboard health-check endpoint.
# We'll confirm this against the Go dashboard implementation.
variable "dashboard_health_check_path" {
  description = "Health-check path for the dashboard target group"
  type        = string
  default     = "/healthz"
}

# Public HTTPS access.
# IPv4 internet access is required for a public-facing service.
variable "allowed_ingress_cidrs" {
  description = "IPv4 CIDR ranges allowed to access the ALB over HTTPS"
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

# Short resource prefix to satisfy AWS naming limits.
# Example: urlsv2-dev
variable "name_prefix" {
  description = "Short prefix for ALB and target group names"
  type        = string

  validation {
    condition     = length(var.name_prefix) <= 20
    error_message = "Name prefix must not exceed 20 characters."
  }
}

# VPC CIDR used for ALB outbound traffic.
variable "vpc_cidr" {
  description = "CIDR block of the application VPC"
  type        = string
}