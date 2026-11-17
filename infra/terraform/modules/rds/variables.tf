# ============================================================
# RDS PostgreSQL - Input Variables
# ============================================================

variable "name_prefix" {
  description = "Prefix used to name RDS resources."
  type        = string
}

variable "vpc_id" {
  description = "VPC where the PostgreSQL database will run."
  type        = string
}

variable "private_subnet_ids" {
  description = "Private subnet IDs across at least two Availability Zones."
  type        = list(string)

  validation {
    condition     = length(var.private_subnet_ids) >= 2
    error_message = "RDS requires at least two private subnets."
  }
}

variable "allowed_security_group_ids" {
  description = "ECS security groups permitted to connect to PostgreSQL."
  type        = map(string)
}

variable "database_name" {
  description = "Initial PostgreSQL database name."
  type        = string
  default     = "urlshortener"
}

variable "master_username" {
  description = "PostgreSQL master username."
  type        = string
  default     = "urlshortener_admin"
}

variable "engine_version" {
  description = "PostgreSQL major engine version."
  type        = string
  default     = "16"
}

variable "instance_class" {
  description = "RDS instance size for development."
  type        = string
  default     = "db.t4g.micro"
}

variable "allocated_storage" {
  description = "Initial database storage in GiB."
  type        = number
  default     = 20
}

variable "backup_retention_period" {
  description = "Number of days to retain automated backups."
  type        = number
  default     = 1
}

variable "multi_az" {
  description = "Whether to provision a Multi-AZ database."
  type        = bool
  default     = false
}

variable "deletion_protection" {
  description = "Protect the database against accidental deletion."
  type        = bool
  default     = true
}

variable "skip_final_snapshot" {
  description = "Skip a final snapshot when deleting the RDS instance. Use only for disposable environments."
  type        = bool
  default     = false
}

# Number of days to retain RDS PostgreSQL and upgrade logs.
variable "log_retention_days" {
  description = "CloudWatch retention period for RDS logs"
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
