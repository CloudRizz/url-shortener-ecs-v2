
# Project identifier used when naming ECR repositories.
variable "project_name" {
  description = "Name of the project"
  type        = string
}

# Deployment environment, such as dev or prod.
variable "environment" {
  description = "Deployment environment"
  type        = string
}

# Services requiring separate Docker image repositories.
variable "service_names" {
  description = "Names of services requiring ECR repositories"
  type        = set(string)

  default = [
    "api",
    "worker",
    "dashboard"
  ]
}

# Number of recent container images to retain per repository.
# Older images are automatically removed to limit storage costs.
variable "image_retention_count" {
  description = "Maximum number of recent images to retain"
  type        = number
  default     = 10

  validation {
    condition     = var.image_retention_count >= 1
    error_message = "Image retention count must be at least 1."
  }
}

variable "force_delete" {
  description = "Delete ECR images with repositories during teardown."
  type        = bool
  default     = false
}
