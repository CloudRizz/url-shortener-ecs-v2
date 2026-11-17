# Store Application Load Balancer access logs in a dedicated S3 bucket.
resource "aws_s3_bucket" "alb_access_logs" {
  # checkov:skip=CKV_AWS_145:ALB access logs require SSE-S3 encryption rather than SSE-KMS.
  # checkov:skip=CKV_AWS_144:Cross-region replication is not required for disposable development ALB logs.
  # checkov:skip=CKV_AWS_18:Avoid recursive S3 server access logging for the dedicated ALB log destination.
  # checkov:skip=CKV2_AWS_62:S3 event notifications are not required for ALB access log processing.
  bucket_prefix = "${var.name_prefix}-alb-logs-"

  # Allow log objects to be deleted during development teardown.
  force_destroy = var.environment == "dev"

  tags = {
    Name = "${var.name_prefix}-alb-access-logs"
  }
}

# Preserve previous versions of ALB access log objects.
resource "aws_s3_bucket_versioning" "alb_access_logs" {
  bucket = aws_s3_bucket.alb_access_logs.id

  versioning_configuration {
    status = "Enabled"
  }
}

# Encrypt ALB access logs using S3-managed encryption keys.
resource "aws_s3_bucket_server_side_encryption_configuration" "alb_access_logs" {
  bucket = aws_s3_bucket.alb_access_logs.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Prevent public access to the ALB access logs bucket.
resource "aws_s3_bucket_public_access_block" "alb_access_logs" {
  bucket = aws_s3_bucket.alb_access_logs.id

  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

# Automatically delete ALB access logs after 7 days.
resource "aws_s3_bucket_lifecycle_configuration" "alb_access_logs" {
  bucket = aws_s3_bucket.alb_access_logs.id

  rule {
    id     = "expire-alb-access-logs"
    status = "Enabled"

    filter {
      prefix = ""
    }

    # Remove incomplete multipart uploads after 7 days.
    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }

    expiration {
      days = 7
    }
    noncurrent_version_expiration {
      noncurrent_days = 7
    }
  }
}

# Retrieve the AWS account ID for restricted ALB log delivery.
data "aws_caller_identity" "current" {}

# Retrieve the current AWS Region.
data "aws_region" "current" {}

# Allow AWS ALB log delivery to write only to the designated S3 path.
resource "aws_s3_bucket_policy" "alb_access_logs" {
  bucket = aws_s3_bucket.alb_access_logs.id

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "AllowALBLogDelivery"
        Effect = "Allow"

        Principal = {
          Service = "logdelivery.elasticloadbalancing.amazonaws.com"
        }

        Action = "s3:PutObject"

        Resource = "${aws_s3_bucket.alb_access_logs.arn}/AWSLogs/${data.aws_caller_identity.current.account_id}/*"

        Condition = {
          ArnLike = {
            "aws:SourceArn" = "arn:aws:elasticloadbalancing:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:loadbalancer/*"
          }
        }
      }
    ]
  })
}
