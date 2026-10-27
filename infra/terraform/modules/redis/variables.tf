# ============================================================
# Redis - Input Variables
# ============================================================

variable "name_prefix" {
  description = "Prefix for Redis resources."
  type        = string
}

variable "vpc_id" {
  description = "VPC containing Redis."
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnets for Redis."
  type        = list(string)

  validation {
    condition     = length(var.private_subnet_ids) >= 2
    error_message = "Redis requires at least two private subnets."
  }
}

variable "allowed_security_group_id" {
  description = "API security group allowed to access Redis."
  type        = string
}

variable "node_type" {
  description = "ElastiCache node instance type."
  type        = string
  default     = "cache.t4g.micro"
}

variable "engine_version" {
  description = "Redis OSS engine version."
  type        = string
  default     = "7.1"
}

variable "port" {
  description = "Redis connection port."
  type        = number
  default     = 6379
}
