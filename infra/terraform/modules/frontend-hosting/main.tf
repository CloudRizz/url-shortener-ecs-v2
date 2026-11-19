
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
  # checkov:skip=CKV_AWS_18:Frontend assets are temporary; S3 server access logging is deferred for development.
  # checkov:skip=CKV2_AWS_62:Static React hosting does not require S3 event notifications.
  # checkov:skip=CKV_AWS_145:SSE-S3 encryption is enabled; customer-managed KMS is deferred for development.
  # checkov:skip=CKV_AWS_144:Cross-region replication is unnecessary for disposable frontend assets.

  bucket_prefix = "${var.name_prefix}-frontend-"

  # Allow Terraform to empty this disposable development bucket.
  force_destroy = true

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
  # checkov:skip=CKV_AWS_68:CloudFront WAF is deferred for development; API requests remain protected by ALB WAF.
  # checkov:skip=CKV_AWS_374:Shrnk is intentionally accessible globally.
  # checkov:skip=CKV_AWS_86:CloudFront access logging is deferred for temporary development testing.
  # checkov:skip=CKV_AWS_310:Origin failover is deferred for this single-region development deployment.
  # checkov:skip=CKV2_AWS_47:CloudFront WAF is not configured; the API is protected by ALB WAF.
  # checkov:skip=CKV2_AWS_32:AWS-managed SecurityHeadersPolicy is attached to all four cache behaviours; Checkov does not recognise the managed policy ID.

  enabled         = true
  is_ipv6_enabled = true
  comment         = "${var.name_prefix} frontend"

  default_root_object = "index.html"

  aliases = [var.domain_name]

  # ----------------------------------------------------------
  # Origins
  # ----------------------------------------------------------

  # Default origin: React frontend assets stored in S3.
  origin {
    domain_name              = aws_s3_bucket.frontend.bucket_regional_domain_name
    origin_id                = "frontend-s3"
    origin_access_control_id = aws_cloudfront_origin_access_control.frontend.id
  }

  # API origin: FastAPI behind the HTTPS Application Load Balancer.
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

  # ----------------------------------------------------------
  # Default cache behaviour - React frontend
  # ----------------------------------------------------------

  # Serve React and static assets from private S3.
  default_cache_behavior {
    target_origin_id       = "frontend-s3"
    viewer_protocol_policy = "redirect-to-https"

    allowed_methods = ["GET", "HEAD"]
    cached_methods  = ["GET", "HEAD"]

    compress = true

    # AWS-managed CachingOptimized policy.
    cache_policy_id = "658327ea-f89d-4fab-a63d-7e88639e58f6"

    # AWS-managed SecurityHeadersPolicy.
    response_headers_policy_id = "67f7725c-6f97-4210-82d7-5512b31e9d03"
  }

  # ----------------------------------------------------------
  # Ordered cache behaviour - Short-link redirects
  # ----------------------------------------------------------

  # Route /s/{short_id} to FastAPI without CloudFront caching.
  ordered_cache_behavior {
    path_pattern           = "/s/*"
    target_origin_id       = "api-alb"
    viewer_protocol_policy = "redirect-to-https"

    allowed_methods = ["GET", "HEAD", "OPTIONS"]
    cached_methods  = ["GET", "HEAD"]

    compress = true

    # AWS-managed CachingDisabled policy.
    cache_policy_id = "4135ea2d-6df8-44a3-9df3-4b5a84be39ad"

    # AWS-managed AllViewerExceptHostHeader policy.
    origin_request_policy_id = "b689b0a8-53d0-40ab-baf2-68738e2966ac"

    # Apply security headers to short-link responses.
    response_headers_policy_id = "67f7725c-6f97-4210-82d7-5512b31e9d03"
  }

  # ----------------------------------------------------------
  # Ordered cache behaviour - URL creation
  # ----------------------------------------------------------

  # Allow React to create shortened URLs using POST /shorten.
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

    # Disable caching for API requests.
    cache_policy_id = "4135ea2d-6df8-44a3-9df3-4b5a84be39ad"

    # Forward viewer request details except the Host header.
    origin_request_policy_id = "b689b0a8-53d0-40ab-baf2-68738e2966ac"

    # Apply security headers to URL creation responses.
    response_headers_policy_id = "67f7725c-6f97-4210-82d7-5512b31e9d03"
  }

  # ----------------------------------------------------------
  # Ordered cache behaviour - Analytics
  # ----------------------------------------------------------

  # Forward /stats/{short_id} to FastAPI without caching.
  ordered_cache_behavior {
    path_pattern           = "/stats/*"
    target_origin_id       = "api-alb"
    viewer_protocol_policy = "redirect-to-https"

    allowed_methods = ["GET", "HEAD", "OPTIONS"]
    cached_methods  = ["GET", "HEAD"]

    compress = true

    # AWS-managed CachingDisabled policy.
    cache_policy_id = "4135ea2d-6df8-44a3-9df3-4b5a84be39ad"

    # AWS-managed AllViewerExceptHostHeader policy.
    origin_request_policy_id = "b689b0a8-53d0-40ab-baf2-68738e2966ac"

    # Apply security headers to analytics responses.
    response_headers_policy_id = "67f7725c-6f97-4210-82d7-5512b31e9d03"
  }

  # ----------------------------------------------------------
  # Geographic restrictions
  # ----------------------------------------------------------

  # Shrnk is intentionally accessible globally.
  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  # ----------------------------------------------------------
  # HTTPS - Custom domain certificate
  # ----------------------------------------------------------

  # CloudFront requires an ACM certificate from us-east-1.
  viewer_certificate {
    acm_certificate_arn      = var.certificate_arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }

  # Use lower-cost CloudFront edge locations for development.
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
