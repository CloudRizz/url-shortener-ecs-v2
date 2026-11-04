variable "name_prefix" {
  description = "Resource naming prefix"
  type        = string
}

variable "alb_arn" {
  description = "ARN of the ALB to protect"
  type        = string
}

variable "rate_limit_per_5_minutes" {
  description = "Requests per IP over five minutes"
  type        = number
  default     = 2000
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
