
# ============================================================
# URL Shortener ECS V2 - Development Infrastructure
# ============================================================

# Region: eu-west-2 | Private ECS | No NAT Gateway


# ============================================================
# 1. AWS Availability Zones
# ============================================================

# Retrieve available AWS Availability Zones.
data "aws_availability_zones" "available" {
  state = "available"
}


# ============================================================
# 2. VPC Networking
# ============================================================

# Create public ALB subnets and private application subnets.
module "vpc" {
  source = "../../modules/vpc"

  project_name = "url-shortener-ecs-v2"
  environment  = "dev"

  vpc_cidr = var.vpc_cidr

  availability_zones = [
    "eu-west-2a",
    "eu-west-2b"
  ]

  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
}


# ============================================================
# 3. VPC Endpoints
# ============================================================

# Provide private ECR, S3, SQS, CloudWatch and Secrets Manager connectivity.
module "vpc_endpoints" {
  source = "../../modules/vpc-endpoints"

  project_name = "url-shortener-ecs-v2"
  environment  = "dev"
  aws_region   = var.aws_region

  vpc_id                  = module.vpc.vpc_id
  vpc_cidr                = module.vpc.vpc_cidr
  private_subnet_ids      = module.vpc.private_subnet_ids
  private_route_table_ids = module.vpc.private_route_table_ids
}


# ============================================================
# 4. Amazon ECR
# ============================================================

# Create three immutable container repositories with image scanning.
module "ecr" {
  source = "../../modules/ecr"

  project_name = "url-shortener-ecs-v2"
  environment  = "dev"

  service_names = [
    "api",
    "worker",
    "dashboard"
  ]

  image_retention_count = 10
  force_delete          = true
}


# ============================================================
# 5. Amazon SQS
# ============================================================

# Configure asynchronous click processing with a dead-letter queue.
module "sqs" {
  source = "../../modules/sqs"

  project_name = "url-shortener-ecs-v2"
  environment  = "dev"

  visibility_timeout_seconds = 60
  max_receive_count          = 5

  message_retention_seconds = 345600
  dlq_retention_seconds     = 1209600
}


# ============================================================
# 6. IAM Roles and Permissions
# ============================================================

# Create separate execution and task roles with least-privilege access.
module "iam" {
  source = "../../modules/iam"

  project_name = "url-shortener-ecs-v2"
  environment  = "dev"

  sqs_queue_arn = module.sqs.queue_arn

  ecr_repository_arns = [
    module.ecr.repository_arns["api"],
    module.ecr.repository_arns["worker"],
    module.ecr.repository_arns["dashboard"]
  ]

  # Allow ECS to retrieve only explicitly configured secrets.
  # compact() removes null values before passing ARNs to IAM.
  execution_secret_arns = compact([
    var.dashboard_api_key_secret_arn,
    var.api_database_secret_arn,
    var.worker_database_secret_arn,
    var.dashboard_database_secret_arn
  ])
}


# ============================================================
# 7. ACM TLS Certificate
# ============================================================

# Issue a DNS-validated certificate for the API and dashboard.
module "acm" {
  source = "../../modules/acm"

  domain_name = "url.twrz.co.uk"

  subject_alternative_names = [
    "url-dashboard.twrz.co.uk"
  ]

  route53_zone_id = "Z0280982DGM72ZMRTH0P"
  name_prefix     = "urlsv2-dev"
}


# ============================================================
# 8. Application Load Balancer
# ============================================================

# Route public HTTPS traffic to private API and dashboard services.
module "alb" {
  source = "../../modules/alb"

  project_name = "url-shortener-ecs-v2"
  environment  = "dev"
  name_prefix  = "urlsv2-dev"

  vpc_id            = module.vpc.vpc_id
  vpc_cidr          = module.vpc.vpc_cidr
  public_subnet_ids = module.vpc.public_subnet_ids

  certificate_arn = module.acm.certificate_arn

  api_port       = 8080
  dashboard_port = 8081

  api_health_check_path       = "/healthz"
  dashboard_health_check_path = "/healthz"

  # Allow HTTPS ingress; AWS WAF will be configured later.
  allowed_ingress_cidrs = [
    "0.0.0.0/0"
  ]
}


# ============================================================
# 9. ECS Fargate
# ============================================================

# Run API, worker and dashboard services in private subnets.
module "ecs" {
  source     = "../../modules/ecs"
  depends_on = [module.alb]

  name_prefix = "urlsv2-dev"


  # Networking and security groups.
  vpc_id                  = module.vpc.vpc_id
  vpc_cidr                = module.vpc.vpc_cidr
  private_subnet_ids      = module.vpc.private_subnet_ids
  alb_security_group_id   = module.alb.alb_security_group_id
  rds_security_group_id   = module.rds.security_group_id
  redis_security_group_id = module.redis.security_group_id

  # Application service configuration.
  sqs_queue_url = module.sqs.queue_url
  redis_url     = "rediss://${module.redis.endpoint}:${module.redis.port}"

  # ALB target groups for public-facing services.
  api_target_group_arn       = module.alb.api_target_group_arn
  dashboard_target_group_arn = module.alb.dashboard_target_group_arn

  # Execution and application task roles.
  execution_role_arn      = module.iam.ecs_execution_role_arn
  api_task_role_arn       = module.iam.api_task_role_arn
  worker_task_role_arn    = module.iam.worker_task_role_arn
  dashboard_task_role_arn = module.iam.dashboard_task_role_arn

  # Inject the dashboard API key from Secrets Manager.
  dashboard_api_key_secret_arn = var.dashboard_api_key_secret_arn

  # Inject service-specific PostgreSQL connection strings.
  api_database_secret_arn       = var.api_database_secret_arn
  worker_database_secret_arn    = var.worker_database_secret_arn
  dashboard_database_secret_arn = var.dashboard_database_secret_arn

  # Placeholder images until CI/CD publishes production-ready images.
  api_image       = "${module.ecr.repository_urls["api"]}:bootstrap"
  worker_image    = "${module.ecr.repository_urls["worker"]}:bootstrap"
  dashboard_image = "${module.ecr.repository_urls["dashboard"]}:bootstrap"

  # Allocate 0.25 vCPU and 512 MiB memory per task.
  task_cpu    = 256
  task_memory = 512

  # Keep all services stopped until integration testing.
  api_desired_count       = 0
  worker_desired_count    = 0
  dashboard_desired_count = 0

  # Reduce development monitoring costs.
  enable_container_insights = false
  log_retention_days        = 7
}


# ============================================================
# 10. RDS PostgreSQL
# ============================================================

# Deploy encrypted PostgreSQL privately with ECS-only database access.
module "rds" {
  source = "../../modules/rds"

  name_prefix = "urlsv2-dev"

  vpc_id             = module.vpc.vpc_id
  private_subnet_ids = module.vpc.private_subnet_ids

  # Permit database connections from API, worker and dashboard.
  allowed_security_group_ids = {
    api       = module.ecs.api_security_group_id
    worker    = module.ecs.worker_security_group_id
    dashboard = module.ecs.dashboard_security_group_id
  }

  database_name = "urlshortener"
  multi_az      = false

  deletion_protection = false
  skip_final_snapshot = true
}


# ============================================================
# 11. ElastiCache Redis
# ============================================================

# Deploy a private Redis cache accessible only by the API.
module "redis" {
  source = "../../modules/redis"

  name_prefix = "urlsv2-dev"

  vpc_id             = module.vpc.vpc_id
  private_subnet_ids = module.vpc.private_subnet_ids

  allowed_security_group_id = module.ecs.api_security_group_id

  node_type      = "cache.t4g.micro"
  engine_version = "7.1"
  port           = 6379
}


# ============================================================
# AWS WAF - Protect public Application Load Balancer
# ============================================================
module "waf" {
  source = "../../modules/waf"

  name_prefix              = "urlsv2-dev"
  alb_arn                  = module.alb.alb_arn
  rate_limit_per_5_minutes = 2000
}


# ============================================================
# Route 53 - Application DNS
# ============================================================

resource "aws_route53_record" "application" {
  for_each = {
    api       = "url.twrz.co.uk"
    dashboard = "url-dashboard.twrz.co.uk"
  }

  zone_id = "Z0280982DGM72ZMRTH0P"
  name    = each.value
  type    = "A"

  alias {
    name                   = module.alb.alb_dns_name
    zone_id                = module.alb.alb_zone_id
    evaluate_target_health = false
  }
}
