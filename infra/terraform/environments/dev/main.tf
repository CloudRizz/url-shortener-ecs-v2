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

# Private connectivity to AWS services without a NAT Gateway.
# Interface endpoints are deployed across both private subnets.
# The S3 Gateway endpoint updates our private route tables.
module "vpc_endpoints" {
  source = "../../modules/vpc-endpoints"

  project_name = "url-shortener-ecs-v2"
  environment  = "dev"
  aws_region   = var.aws_region

  # Reference resources managed by the existing VPC module.
  # This avoids hardcoding AWS-generated resource IDs.
  vpc_id                  = module.vpc.vpc_id
  vpc_cidr                = module.vpc.vpc_cidr
  private_subnet_ids      = module.vpc.private_subnet_ids
  private_route_table_ids = module.vpc.private_route_table_ids
}


# Amazon ECR repositories for our three application services.
# Each service has its own repository for independent deployments.
module "ecr" {
  source = "../../modules/ecr"

  project_name = "url-shortener-ecs-v2"
  environment  = "dev"

  # Separate image repositories for each ECS service.
  service_names = [
    "api",
    "worker",
    "dashboard"
  ]

  # Keep only the 10 most recent images per repository.
  # This helps control ECR storage costs.
  image_retention_count = 10
}


# SQS messaging infrastructure for asynchronous URL click processing.
# Includes the main queue and a dead-letter queue for failed messages.
module "sqs" {
  source = "../../modules/sqs"

  project_name = "url-shortener-ecs-v2"
  environment  = "dev"

  # Allow the worker up to 60 seconds to process a message.
  visibility_timeout_seconds = 60

  # Move messages to the DLQ after five unsuccessful receives.
  max_receive_count = 5

  # Retain main queue messages for four days.
  message_retention_seconds = 345600

  # Retain failed messages for 14 days for investigation.
  dlq_retention_seconds = 1209600
}

# IAM roles and least-privilege permissions for ECS Fargate.
# Separates ECS execution permissions from application permissions.
module "iam" {
  source = "../../modules/iam"

  project_name = "url-shortener-ecs-v2"
  environment  = "dev"

  # Reference the SQS queue created by our SQS module.
  # Terraform automatically establishes the dependency.
  sqs_queue_arn = module.sqs.queue_arn

  # ECR repositories used by our three application services.
  ecr_repository_arns = [
    module.ecr.repository_arns["api"],
    module.ecr.repository_arns["worker"],
    module.ecr.repository_arns["dashboard"]
  ]

  # No secrets are authorised yet.
  # We'll add the required application secrets when configuring ECS/RDS.
  execution_secret_arns = []
}

# ACM certificate for the URL shortener and dashboard.
module "acm" {
  source = "../../modules/acm"

  domain_name = "url.twrz.co.uk"

  subject_alternative_names = [
    "url-dashboard.twrz.co.uk"
  ]

  route53_zone_id = "Z0280982DGM72ZMRTH0P"
  name_prefix     = "urlsv2-dev"
}

# Public Application Load Balancer.
module "alb" {
  source = "../../modules/alb"

  project_name = "url-shortener-ecs-v2"
  environment  = "dev"
  name_prefix  = "urlsv2-dev"

  # Networking from our existing VPC module.
  vpc_id            = module.vpc.vpc_id
  vpc_cidr          = module.vpc.vpc_cidr
  public_subnet_ids = module.vpc.public_subnet_ids

  # Use the certificate only after ACM DNS validation.
  certificate_arn = module.acm.certificate_arn

  # Application container ports.
  api_port       = 8080
  dashboard_port = 8081

  # Application health checks.
  api_health_check_path       = "/healthz"
  dashboard_health_check_path = "/healthz"

  # Public HTTPS access.
  allowed_ingress_cidrs = ["0.0.0.0/0"]
}
