# ARN of the DNS-validated ACM certificate.
# Referencing the validation resource ensures the ALB
# waits until certificate validation is complete.
output "certificate_arn" {
  description = "ARN of the validated ACM certificate"
  value       = aws_acm_certificate_validation.main.certificate_arn
}

# Primary domain covered by the certificate.
output "domain_name" {
  description = "Primary domain name of the ACM certificate"
  value       = aws_acm_certificate.main.domain_name
}

# Additional domains covered by the certificate.
output "subject_alternative_names" {
  description = "Additional domain names covered by the certificate"
  value       = aws_acm_certificate.main.subject_alternative_names
}
