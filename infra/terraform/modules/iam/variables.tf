# Project name used to construct IAM role and policy names.
variable "project_name" {
  description = "Project name used in IAM resource names"
  type        = string
}

# Environment identifier, such as dev or prod.
variable "environment" {
  description = "Deployment environment"
  type        = string
}

# ARN of the main SQS queue.
# The API will send messages; the worker will consume them.
variable "sqs_queue_arn" {
  description = "ARN of the main SQS queue"
  type        = string
}

# ARNs of the three ECR repositories.
# These are retained as module inputs for future repository-scoped policies.
variable "ecr_repository_arns" {
  description = "ARNs of the API, worker and dashboard ECR repositories"
  type        = list(string)
}

# Optional Secrets Manager ARNs required during ECS task startup.
# An empty list means no secret-read permission is granted.
variable "execution_secret_arns" {
  description = "Secrets Manager secret ARNs accessible to the ECS execution role"
  type        = list(string)
  default     = []
}

variable "database_init_master_secret_arn" {
  description = "ARN of the AWS-managed RDS administrator secret"
  type        = string
}

variable "database_init_application_secret_arns" {
  description = "Application secrets the initialisation task can manage"
  type        = list(string)
}


# Controls optional IAM policy creation without relying on
# ARNs that may be unknown until Terraform apply.
variable "enable_execution_secrets_policy" {
  description = "Create ECS execution-role secret retrieval policy"
  type        = bool
  default     = false
}
