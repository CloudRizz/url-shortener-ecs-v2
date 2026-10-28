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
