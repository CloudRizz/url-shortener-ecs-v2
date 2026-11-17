# Primary domain name for the ACM certificate.
variable "domain_name" {
  description = "Primary domain name covered by the ACM certificate"
  type        = string
}

# Additional domains covered by the same certificate.
variable "subject_alternative_names" {
  description = "Additional DNS names covered by the ACM certificate"
  type        = list(string)
  default     = []
}

# Existing public Route 53 hosted zone used for DNS validation.
variable "route53_zone_id" {
  description = "Route 53 public hosted zone ID for certificate validation"
  type        = string
}

# Resource naming prefix for identification and tagging.
variable "name_prefix" {
  description = "Project and environment identifier used for resource tags"
  type        = string
}
