
# Create one ECR repository for each application service.
resource "aws_ecr_repository" "services" {
  # checkov:skip=CKV_AWS_136:ECR uses AES256 encryption for cost-controlled development; customer-managed KMS is a production hardening option.
  for_each = var.service_names

  name = "${var.project_name}-${var.environment}-${each.key}"


  # Prevent existing image tags from being overwritten.
  # This supports traceable deployments and reliable rollbacks.
  image_tag_mutability = "IMMUTABLE"

  # Encrypt container images at rest using AWS-managed encryption.
  encryption_configuration {
    encryption_type = "AES256"
  }

  # Scan newly pushed images for known vulnerabilities.
  image_scanning_configuration {
    scan_on_push = true
  }

  # Prevent accidental deletion of repositories containing images.
  force_delete = var.force_delete

  tags = {
    Name = "${var.project_name}-${var.environment}-${each.key}"
  }
}

# Automatically expire older images to reduce storage costs.
resource "aws_ecr_lifecycle_policy" "services" {
  for_each = aws_ecr_repository.services

  repository = each.value.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Retain the most recent container images"

        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = var.image_retention_count
        }

        action = {
          type = "expire"
        }
      }
    ]
  })
}
