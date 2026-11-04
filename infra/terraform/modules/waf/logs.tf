# Store AWS WAF security logs in CloudWatch.
resource "aws_cloudwatch_log_group" "waf" {
  # checkov:skip=CKV_AWS_158:CloudWatch default encryption is used in cost-controlled development; customer-managed KMS is a production hardening option.
  # checkov:skip=CKV_AWS_338:Seven-day log retention is intentional for the temporary development environment.
  name              = "aws-waf-logs-${var.name_prefix}"
  retention_in_days = var.log_retention_days

  tags = {
    Name = "${var.name_prefix}-waf-logs"
  }
}

# Enable AWS WAF logging to CloudWatch.
resource "aws_wafv2_web_acl_logging_configuration" "main" {
  resource_arn            = aws_wafv2_web_acl.main.arn
  log_destination_configs = [aws_cloudwatch_log_group.waf.arn]

  # Hide sensitive HTTP headers from WAF logs.
  redacted_fields {
    single_header {
      name = "authorization"
    }
  }

  redacted_fields {
    single_header {
      name = "cookie"
    }
  }

  redacted_fields {
    single_header {
      name = "x-api-key"
    }
  }

  # Hide URL query parameters that might contain sensitive data.
  redacted_fields {
    query_string {}
  }

  # Log blocked and counted requests to reduce monitoring costs.
  logging_filter {
    default_behavior = "DROP"

    filter {
      behavior    = "KEEP"
      requirement = "MEETS_ANY"

      condition {
        action_condition {
          action = "BLOCK"
        }
      }

      condition {
        action_condition {
          action = "COUNT"
        }
      }
    }
  }
}
