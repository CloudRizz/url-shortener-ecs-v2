terraform {
  # Store development Terraform state remotely in S3
  backend "s3" {
    bucket = "url-shortener-ecs-v2-tfstate-241533134898"

    # Keep development state separate from other environments
    key = "url-shortener-ecs-v2/dev/terraform.tfstate"

    # AWS London region
    region = "eu-west-2"

    # Encrypt state at rest
    encrypt = true

    # Enable native S3 state locking without DynamoDB
    use_lockfile = true
  }
}
