
# ============================================================
# URL Shortener ECS V2 - Development Infrastructure
# ============================================================

# Region: eu-west-2 | Private ECS | No NAT Gateway

# ============================================================
# GitHub Actions - Shared OIDC Provider
# ============================================================

# Reference the account-level OIDC provider managed by bootstrap.
data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
}

# ============================================================
# VPC Networking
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
# VPC Endpoints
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
# Amazon ECR
# ============================================================

# Create four immutable container repositories with image scanning.
module "ecr" {
  source = "../../modules/ecr"

  project_name = "url-shortener-ecs-v2"
  environment  = "dev"

  service_names = [
    "api",
    "worker",
    "dashboard",
    "database-init"
  ]

  image_retention_count = 10
  force_delete          = true
}

# ============================================================
# Amazon SQS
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
# IAM Roles and Permissions
# ============================================================

# Create least-privilege IAM roles for ECS services and database initialisation.
module "iam" {
  source = "../../modules/iam"

  project_name = "url-shortener-ecs-v2"
  environment  = "dev"

  # Grant the worker access to its SQS queue.
  sqs_queue_arn = module.sqs.queue_arn

  # Restrict ECR access to our three application repositories.
  ecr_repository_arns = [
    module.ecr.repository_arns["api"],
    module.ecr.repository_arns["worker"],
    module.ecr.repository_arns["dashboard"]
  ]

  # Enable creation of the ECS execution-role secrets policy.
  enable_execution_secrets_policy = true

  # Grant ECS access only to the specified application secrets.
  execution_secret_arns = compact([
    aws_secretsmanager_secret.application["dashboard-api-key"].arn,
    aws_secretsmanager_secret.application["api-database-url"].arn,
    aws_secretsmanager_secret.application["worker-database-url"].arn,
    aws_secretsmanager_secret.application["dashboard-database-url"].arn,
    aws_secretsmanager_secret.redis_auth.arn
  ])

  # Allow database initialisation to retrieve the RDS master secret.
  database_init_master_secret_arn = module.rds.master_secret_arn

  # Allow database initialisation to manage application credential secrets.
  database_init_application_secret_arns = [
    for secret in aws_secretsmanager_secret.application : secret.arn
  ]
}

# ============================================================
# ACM TLS Certificate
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
# Application Load Balancer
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

  # Allow HTTPS ingress; the ALB is protected by AWS WAF.
  allowed_ingress_cidrs = [
    "0.0.0.0/0"
  ]
}

# ============================================================
# ECS Fargate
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

  # Reference the Redis password stored securely in Secrets Manager.
  redis_auth_secret_arn = aws_secretsmanager_secret.redis_auth.arn

  # ALB target groups for public-facing services.
  api_target_group_arn       = module.alb.api_target_group_arn
  dashboard_target_group_arn = module.alb.dashboard_target_group_arn

  # Execution and application task roles.
  execution_role_arn      = module.iam.ecs_execution_role_arn
  api_task_role_arn       = module.iam.api_task_role_arn
  worker_task_role_arn    = module.iam.worker_task_role_arn
  dashboard_task_role_arn = module.iam.dashboard_task_role_arn

  # Inject the dashboard API key from Secrets Manager.
  dashboard_api_key_secret_arn = aws_secretsmanager_secret.application["dashboard-api-key"].arn

  # Inject service-specific PostgreSQL connection strings.
  api_database_secret_arn       = aws_secretsmanager_secret.application["api-database-url"].arn
  worker_database_secret_arn    = aws_secretsmanager_secret.application["worker-database-url"].arn
  dashboard_database_secret_arn = aws_secretsmanager_secret.application["dashboard-database-url"].arn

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
# RDS PostgreSQL
# ============================================================

# Deploy encrypted PostgreSQL privately with ECS-only database access.
module "rds" {
  source = "../../modules/rds"

  name_prefix = "urlsv2-dev"

  vpc_id             = module.vpc.vpc_id
  private_subnet_ids = module.vpc.private_subnet_ids

  # Permit database connections from API, worker and dashboard.
  allowed_security_group_ids = {
    api           = module.ecs.api_security_group_id
    worker        = module.ecs.worker_security_group_id
    dashboard     = module.ecs.dashboard_security_group_id
    database_init = module.database_init.security_group_id
  }

  database_name = "urlshortener"
  multi_az      = false

  deletion_protection = false
  skip_final_snapshot = true
}

# ============================================================
# ElastiCache Redis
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

  # Retrieve the Redis password securely from Secrets Manager.
  auth_token = ephemeral.aws_secretsmanager_secret_version.redis_auth.secret_string

  # Keep the ElastiCache password version aligned with Secrets Manager.
  auth_token_version = aws_secretsmanager_secret_version.redis_auth.secret_string_wo_version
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

# ============================================================
# Application Secrets - AWS Secrets Manager
# ============================================================

# Terraform owns secret resources, not their secret values.
# Values will be populated securely during database bootstrap.

resource "aws_secretsmanager_secret" "application" {
  # checkov:skip=CKV2_AWS_57:Automatic rotation is deferred for temporary development; credential changes require coordinated application updates.
  # checkov:skip=CKV_AWS_149:Secrets use the AWS-managed aws/secretsmanager KMS key in development; customer-managed KMS is optional.
  for_each = toset([
    "api-database-url",
    "worker-database-url",
    "dashboard-database-url",
    "dashboard-api-key"
  ])

  name        = "urlsv2-dev/${each.key}"
  description = "URL Shortener ECS V2 dev secret: ${each.key}"

  # Disposable portfolio environment.
  # Delete without the normal recovery window.
  recovery_window_in_days = 0

  tags = {
    Project     = "url-shortener-ecs-v2"
    Environment = "dev"
    ManagedBy   = "Terraform"
  }
}

# Store Redis authentication credentials separately from database secrets.
resource "aws_secretsmanager_secret" "redis_auth" {
  # checkov:skip=CKV2_AWS_57:Automatic rotation is deferred for temporary development; credential changes require coordinated application updates.
  # checkov:skip=CKV_AWS_149:Secrets use the AWS-managed aws/secretsmanager KMS key in development; customer-managed KMS is optional.
  name        = "urlsv2-dev/redis-auth-token"
  description = "Redis authentication token for URL Shortener ECS V2"

  # Allow complete cleanup during development teardown.
  recovery_window_in_days = 0

  tags = {
    Project     = "url-shortener-ecs-v2"
    Environment = "dev"
    ManagedBy   = "Terraform"
  }
}

# Generate a strong Redis password without storing it in Terraform state.
ephemeral "random_password" "redis_auth" {
  length  = 48
  special = false
}

# Store the generated Redis password without exposing it in Terraform state.
resource "aws_secretsmanager_secret_version" "redis_auth" {
  secret_id = aws_secretsmanager_secret.redis_auth.id

  secret_string_wo         = ephemeral.random_password.redis_auth.result
  secret_string_wo_version = 1
}

# Retrieve the stored Redis password without exposing it in Terraform state.
ephemeral "aws_secretsmanager_secret_version" "redis_auth" {
  secret_id = aws_secretsmanager_secret_version.redis_auth.secret_id
}

# ============================================================
# Database Initialisation - One-off ECS Task
# ============================================================

module "database_init" {
  source = "../../modules/database-init"

  project_name = "url-shortener-ecs-v2"
  environment  = "dev"
  name_prefix  = "urlsv2-dev"
  aws_region   = var.aws_region

  image_repository_url = module.ecr.repository_urls["database-init"]

  database_host     = module.rds.endpoint
  database_port     = module.rds.port
  database_name     = module.rds.database_name
  master_secret_arn = module.rds.master_secret_arn

  execution_role_arn = module.iam.database_init_execution_role_arn
  task_role_arn      = module.iam.database_init_task_role_arn

  application_secret_arns = {
    api       = aws_secretsmanager_secret.application["api-database-url"].arn
    worker    = aws_secretsmanager_secret.application["worker-database-url"].arn
    dashboard = aws_secretsmanager_secret.application["dashboard-database-url"].arn
    api_key   = aws_secretsmanager_secret.application["dashboard-api-key"].arn
  }

  vpc_id                = module.vpc.vpc_id
  vpc_cidr              = module.vpc.vpc_cidr
  rds_security_group_id = module.rds.security_group_id
}

# ============================================================
# GitHub Actions - Deployment IAM Role
# ============================================================

# Allow approved GitHub Actions workflows to assume a dedicated
# IAM role using the shared bootstrap-managed OIDC provider.
module "github_deploy_role" {
  source = "../../modules/github-deploy-role"

  github_oidc_provider_arn = data.aws_iam_openid_connect_provider.github.arn
}
