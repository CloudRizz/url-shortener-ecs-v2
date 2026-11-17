# Define Terraform and AWS provider version requirements
terraform {
  required_version = ">= 1.6.0, < 2.0.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

# Configure the AWS provider for the London region
provider "aws" {
  region = "eu-west-2"

  # Apply consistent tags to supported resources
  default_tags {
    tags = {
      Project     = "url-shortener-ecs-v2"
      Environment = "bootstrap"
      ManagedBy   = "Terraform"
    }
  }
}
