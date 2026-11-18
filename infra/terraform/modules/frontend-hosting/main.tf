
# ============================================================
# Shrnk Frontend Hosting
#
# Private S3 bucket for React static assets.
# CloudFront serves React assets from S3 and routes
# API requests and clean short URLs to FastAPI.
# ============================================================

# ------------------------------------------------------------
# S3 - Private frontend storage
# ------------------------------------------------------------

resource "aws_s3_bucket" "frontend" {
  bucket_prefix = "${var.name_prefix}-frontend-"

  tags = {
    Name = "${var.name_prefix}-frontend"
  }
}

# Prevent all public access to the frontend bucket.
resource "aws_s3_bucket_public_access_block" "frontend" {
  bucket = aws_s3_bucket.frontend.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Disable ACLs and enforce bucket ownership.
resource "aws_s3_bucket_ownership_controls" "frontend" {
  bucket = aws_s3_bucket.frontend.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# Encrypt frontend assets at rest using SSE-S3.
resource "aws_s3_bucket_server_side_encryption_configuration" "frontend" {
  bucket = aws_s3_bucket.frontend.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Retain previous object versions for recovery.
resource "aws_s3_bucket_versioning" "frontend" {
  bucket = aws_s3_bucket.frontend.id

  versioning_configuration {
    status = "Enabled"
  }
}

# Remove noncurrent versions after 30 days to control storage costs.
resource "aws_s3_bucket_lifecycle_configuration" "frontend" {
  bucket = aws_s3_bucket.frontend.id

  rule {
    id     = "expire-old-frontend-versions"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 30
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  depends_on = [
    aws_s3_bucket_versioning.frontend
  ]
}

# ------------------------------------------------------------
# CloudFront - Origin Access Control
# ------------------------------------------------------------

# Authenticate CloudFront requests to the private S3 origin.
resource "aws_cloudfront_origin_access_control" "frontend" {
  name                              = "${var.name_prefix}-frontend-oac"
  description                       = "Origin access control for Shrnk frontend"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# ------------------------------------------------------------
# CloudFront - Distribution
# ------------------------------------------------------------

resource "aws_cloudfront_distribution" "frontend" {
  enabled         = true
  is_ipv6_enabled = true
  comment         = "${var.name_prefix} frontend"

  default_root_object = "index.html"

  aliases = [var.domain_name]

  # Default origin: React frontend assets stored in S3.
  origin {
    domain_name              = aws_s3_bucket.frontend.bucket_regional_domain_name
    origin_id                = "frontend-s3"
    origin_access_control_id = aws_cloudfront_origin_access_control.frontend.id
  }

  # Second origin: FastAPI behind the HTTPS ALB.
  origin {
    domain_name = var.alb_origin_domain_name
    origin_id   = "api-alb"

    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "https-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  # Default: serve React frontend and static assets from private S3.
  default_cache_behavior {
    target_origin_id       = "frontend-s3"
    viewer_protocol_policy = "redirect-to-https"

    allowed_methods = ["GET", "HEAD"]
    cached_methods  = ["GET", "HEAD"]

    compress = true

    # AWS-managed CachingOptimized policy.
    cache_policy_id = "658327ea-f89d-4fab-a63d-7e88639e58f6"
  }

  # Route short-link redirects to FastAPI without CloudFront caching.
  ordered_cache_behavior {
    path_pattern           = "/s/*"
    target_origin_id       = "api-alb"
    viewer_protocol_policy = "redirect-to-https"

    allowed_methods = ["GET", "HEAD", "OPTIONS"]
    cached_methods  = ["GET", "HEAD"]

    compress = true

    cache_policy_id          = "4135ea2d-6df8-44a3-9df3-4b5a84be39ad"
    origin_request_policy_id = "b689b0a8-53d0-40ab-baf2-68738e2966ac"
  }

  # Allow the React frontend to create shortened URLs.
  ordered_cache_behavior {
    path_pattern           = "/shorten"
    target_origin_id       = "api-alb"
    viewer_protocol_policy = "redirect-to-https"

    allowed_methods = [
      "GET", "HEAD", "OPTIONS",
      "PUT", "POST", "PATCH", "DELETE"
    ]
    cached_methods = ["GET", "HEAD"]

    compress = true

    cache_policy_id          = "4135ea2d-6df8-44a3-9df3-4b5a84be39ad"
    origin_request_policy_id = "b689b0a8-53d0-40ab-baf2-68738e2966ac"
  }

  # Forward analytics lookups to FastAPI without caching responses.
  ordered_cache_behavior {
    path_pattern           = "/stats/*"
    target_origin_id       = "api-alb"
    viewer_protocol_policy = "redirect-to-https"

    allowed_methods = ["GET", "HEAD", "OPTIONS"]
    cached_methods  = ["GET", "HEAD"]

    compress = true

    cache_policy_id          = "4135ea2d-6df8-44a3-9df3-4b5a84be39ad"
    origin_request_policy_id = "b689b0a8-53d0-40ab-baf2-68738e2966ac"
  }

  # No geographic restrictions.
  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  # Custom domain certificate issued in us-east-1.
  viewer_certificate {
    acm_certificate_arn      = var.certificate_arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }

  # Lower-cost edge location price class.
  price_class = "PriceClass_100"

  tags = {
    Name = "${var.name_prefix}-frontend"
  }
}

# ------------------------------------------------------------
# S3 - Least-privilege CloudFront bucket policy
# ------------------------------------------------------------

# Permit object reads only from this CloudFront distribution.
data "aws_iam_policy_document" "frontend_bucket" {
  statement {
    sid    = "AllowCloudFrontReadOnly"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }

    actions = [
      "s3:GetObject"
    ]

    resources = [
      "${aws_s3_bucket.frontend.arn}/*"
    ]

    condition {
      test     = "StringEquals"
      variable = "AWS:SourceArn"
      values = [
        aws_cloudfront_distribution.frontend.arn
      ]
    }
  }
}

# Attach the restricted policy to the private frontend bucket.
resource "aws_s3_bucket_policy" "frontend" {
  bucket = aws_s3_bucket.frontend.id
  policy = data.aws_iam_policy_document.frontend_bucket.json

  depends_on = [
    aws_s3_bucket_public_access_block.frontend
  ]
}
