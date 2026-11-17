# Define the minimum terraform version and required providers
terraform {
  required_version = ">= 1.6.0, < 2.0.0"

  # Pin the AWS provider to the version 6 major release
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }

    # Generate credentials without persisting them in Terraform state.
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
  }
}
