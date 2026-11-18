# Declare the AWS provider dependency for this reusable module.
#
# The calling environment controls which AWS region is used:
# - eu-west-2 for the ALB certificate
# - us-east-1 for the CloudFront certificate

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}
