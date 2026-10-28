# Request a public ACM certificate.
# The AWS provider region must match the ALB region (eu-west-2).
resource "aws_acm_certificate" "main" {
  domain_name               = var.domain_name
  subject_alternative_names = var.subject_alternative_names

  validation_method = "DNS"

  # Request the replacement before deleting the existing certificate.
  # This reduces downtime during certificate rotation.
  lifecycle {
    create_before_destroy = true
  }

  tags = {
    Name = "${var.name_prefix}-certificate"
  }
}

# Create Route 53 DNS records to prove domain ownership.
# ACM supplies a validation record for each domain.
resource "aws_route53_record" "validation" {
  for_each = toset(concat([var.domain_name], var.subject_alternative_names))

  zone_id = var.route53_zone_id

  name = one([
    for option in aws_acm_certificate.main.domain_validation_options :
    option.resource_record_name if option.domain_name == each.value
  ])
  type = one([
    for option in aws_acm_certificate.main.domain_validation_options :
    option.resource_record_type if option.domain_name == each.value
  ])
  records = [one([
    for option in aws_acm_certificate.main.domain_validation_options :
    option.resource_record_value if option.domain_name == each.value
  ])]
  ttl = 60

  # Allows Terraform to manage an existing matching validation record.
  allow_overwrite = true
}

# Wait until ACM confirms that all domains are validated.
resource "aws_acm_certificate_validation" "main" {
  certificate_arn = aws_acm_certificate.main.arn

  validation_record_fqdns = [
    for record in aws_route53_record.validation : record.fqdn
  ]
}
