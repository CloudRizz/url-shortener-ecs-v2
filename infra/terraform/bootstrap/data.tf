# Generate an IAM policy document that denies insecure S3 requests
data "aws_iam_policy_document" "terraform_state_tls" {
  statement {
    sid    = "DenyInsecureTransport"
    effect = "Deny"

    # Apply the restriction to every principal
    principals {
      type        = "*"
      identifiers = ["*"]
    }

    actions = ["s3:*"]

    # Protect both the bucket and its objects
    resources = [
      aws_s3_bucket.terraform_state.arn,
      "${aws_s3_bucket.terraform_state.arn}/*"
    ]

    # Reject requests that do not use HTTPS
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}
