variable "name_prefix" {
  description = "Prefix used for Shrnk frontend AWS resources"
  type        = string
}

variable "domain_name" {
  description = "Custom domain for the Shrnk frontend"
  type        = string
}

variable "certificate_arn" {
  description = "ACM certificate ARN in us-east-1 for CloudFront"
  type        = string
}

variable "alb_origin_domain_name" {
  description = "DNS hostname for the HTTPS ALB origin, without https://"
  type        = string
}
