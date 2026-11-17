# Project identifier used for consistent AWS resource naming
variable "project_name" {
  description = "Name of the project"
  type        = string
}

# Environment identifier, such as dev, staging or prod
variable "environment" {
  description = "Deployment environment"
  type        = string
}

# AWS region where the VPC endpoints will be created
variable "aws_region" {
  description = "AWS region for VPC endpoints"
  type        = string
}

# Existing VPC where endpoints will be deployed
variable "vpc_id" {
  description = "ID of the VPC"
  type        = string
}

# Private subnets used by interface endpoints
variable "private_subnet_ids" {
  description = "Private subnet IDs for interface endpoints"
  type        = list(string)
}

# Private route tables used by the S3 Gateway endpoint
variable "private_route_table_ids" {
  description = "Private route table IDs for the S3 Gateway endpoint"
  type        = list(string)
}

# VPC address range used to restrict endpoint HTTPS access
variable "vpc_cidr" {
  description = "VPC IPv4 CIDR block"
  type        = string
} # Project identifier used for consistent AWS resource naming
