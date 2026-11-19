# Default AWS provider — London.
# Existing VPC, ECS, RDS, ALB and other regional resources.
provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "url-shortener-ecs-v2"
      Environment = "dev"
      ManagedBy   = "Terraform"
    }
  }
}

# Secondary AWS provider — Northern Virginia.
# CloudFront requires its custom-domain ACM certificate in us-east-1.
provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"

  default_tags {
    tags = {
      Project     = "url-shortener-ecs-v2"
      Environment = "dev"
      ManagedBy   = "Terraform"
    }
  }
}
