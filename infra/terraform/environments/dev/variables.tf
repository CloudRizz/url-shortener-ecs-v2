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
