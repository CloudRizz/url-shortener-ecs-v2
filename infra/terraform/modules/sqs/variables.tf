
# Project identifier used to name SQS resources.
variable "project_name" {
  description = "Project name used in SQS resource names"
  type        = string
}

# Deployment environment, such as dev or prod.
variable "environment" {
  description = "Deployment environment"
  type        = string
}

# Time a message remains invisible after a worker receives it.
# Must be longer than the worker's processing timeout.
variable "visibility_timeout_seconds" {
  description = "SQS message visibility timeout in seconds"
  type        = number
  default     = 60

  validation {
    condition     = var.visibility_timeout_seconds >= 0 && var.visibility_timeout_seconds <= 43200
    error_message = "Visibility timeout must be between 0 and 43200 seconds."
  }
}

# Number of failed receives before SQS moves a message to the DLQ.
variable "max_receive_count" {
  description = "Maximum receives before moving a message to the DLQ"
  type        = number
  default     = 5

  validation {
    condition     = var.max_receive_count >= 1 && var.max_receive_count <= 1000 && floor(var.max_receive_count) == var.max_receive_count
    error_message = "Max receive count must be an integer between 1 and 1000."
  }
}

# Retain messages in the main queue for four days.
variable "message_retention_seconds" {
  description = "Main queue message retention in seconds"
  type        = number
  default     = 345600
}

# Retain failed messages in the DLQ for 14 days for investigation.
variable "dlq_retention_seconds" {
  description = "Dead-letter queue message retention in seconds"
  type        = number
  default     = 1209600
}
