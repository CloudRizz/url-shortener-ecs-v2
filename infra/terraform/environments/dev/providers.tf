# Configure the AWS provider for the London region
provider "aws" {
  region = var.aws_region

  # Apply consistent tags to supported AWS resources
  default_tags {
    tags = {
      Project     = "url-shortener-ecs-v2"
      Environment = "dev"
      ManagedBy   = "Terraform"
    }
  }
}
