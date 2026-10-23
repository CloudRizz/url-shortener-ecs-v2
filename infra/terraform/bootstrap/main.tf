# Create a uniquely named S3 bucket for Terraform remote state
resource "aws_s3_bucket" "terraform_state" {
  bucket = "url-shortener-ecs-v2-tfstate-241533134898"

  # Prevent accidental destruction of the Terraform state bucket
  lifecycle {
    prevent_destroy = true
  }

  tags = {
    Name = "url-shortener-ecs-v2-terraform-state"
  }
}

# Enable versioning to support recovery of previous state versions
resource "aws_s3_bucket_versioning" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  versioning_configuration {
    status = "Enabled"
  }
}

# Encrypt Terraform state objects using S3-managed encryption
resource "aws_s3_bucket_server_side_encryption_configuration" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Block all forms of public access to the state bucket
resource "aws_s3_bucket_public_access_block" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Disable ACLs and enforce bucket-owner ownership of all objects
resource "aws_s3_bucket_ownership_controls" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# Enforce HTTPS-only access to Terraform state
resource "aws_s3_bucket_policy" "terraform_state" {
  bucket = aws_s3_bucket.terraform_state.id
  policy = data.aws_iam_policy_document.terraform_state_tls.json

  # Ensure public access protection is configured first
  depends_on = [
    aws_s3_bucket_public_access_block.terraform_state
  ]
}