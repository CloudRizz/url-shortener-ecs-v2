# Retrieve available Availability Zones in the London region
data "aws_availability_zones" "available" {
  state = "available"
}

# Deploy the reusable VPC networking module
module "vpc" {
  source = "../../modules/vpc"

  # Project naming and environment configuration
  project_name = "url-shortener-ecs-v2"
  environment  = "dev"

  # VPC network configuration
  vpc_cidr = var.vpc_cidr

  # Distribute public and private subnets across two Availability Zones
  availability_zones = [
    "eu-west-2a",
    "eu-west-2b"
  ]

  # Pass subnet CIDR allocations into the VPC module
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
}
