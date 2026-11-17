
# Repository URLs used when building and pushing Docker images.
# Example: 123456789012.dkr.ecr.eu-west-2.amazonaws.com/project-dev-api
output "repository_urls" {
  description = "ECR repository URLs, keyed by service name"

  value = {
    for service, repository in aws_ecr_repository.services :
    service => repository.repository_url
  }
}

# Repository names for IAM policies, scripts and deployment workflows.
output "repository_names" {
  description = "ECR repository names, keyed by service name"

  value = {
    for service, repository in aws_ecr_repository.services :
    service => repository.name
  }
}

# Repository ARNs for least-privilege IAM permissions.
output "repository_arns" {
  description = "ECR repository ARNs, keyed by service name"

  value = {
    for service, repository in aws_ecr_repository.services :
    service => repository.arn
  }
}
