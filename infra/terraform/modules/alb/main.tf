# Security group for the public Application Load Balancer.
resource "aws_security_group" "alb" {
  name        = "${var.name_prefix}-alb-sg"
  description = "Security group for the public Application Load Balancer"
  vpc_id      = var.vpc_id

  tags = {
    Name = "${var.name_prefix}-alb-sg"
  }
}

# Allow public HTTPS traffic to reach the ALB.
resource "aws_vpc_security_group_ingress_rule" "https" {
  for_each = toset(var.allowed_ingress_cidrs)

  security_group_id = aws_security_group.alb.id

  description = "HTTPS access to the public ALB"
  cidr_ipv4   = each.value
  from_port   = 443
  to_port     = 443
  ip_protocol = "tcp"
}

# Allow the ALB to communicate with the API on port 8080.
resource "aws_vpc_security_group_egress_rule" "api" {
  security_group_id = aws_security_group.alb.id

  description = "Outbound traffic to API targets"
  cidr_ipv4   = var.vpc_cidr
  from_port   = var.api_port
  to_port     = var.api_port
  ip_protocol = "tcp"
}

# Allow the ALB to communicate with the dashboard on port 8081.
resource "aws_vpc_security_group_egress_rule" "dashboard" {
  security_group_id = aws_security_group.alb.id

  description = "Outbound traffic to dashboard targets"
  cidr_ipv4   = var.vpc_cidr
  from_port   = var.dashboard_port
  to_port     = var.dashboard_port
  ip_protocol = "tcp"
}

# Internet-facing ALB across two public subnets.
resource "aws_lb" "main" {
  # Checkov cannot resolve the WAF association across our Terraform modules.
  #checkov:skip=CKV2_AWS_28:WAF association managed in modules/waf/main.tf via module.waf.alb_arn
  name               = "${var.name_prefix}-alb"
  internal           = false
  load_balancer_type = "application"

  security_groups = [aws_security_group.alb.id]
  subnets         = var.public_subnet_ids

  # Send ALB access logs to our dedicated S3 bucket.
  access_logs {
    bucket  = aws_s3_bucket.alb_access_logs.id
    enabled = true
  }

  # Ensure S3 log delivery permissions exist before enabling logging.
  depends_on = [aws_s3_bucket_policy.alb_access_logs]

  # Prevent accidental deletion in production.
  enable_deletion_protection = var.environment == "prod"

  # Reject malformed HTTP headers.
  drop_invalid_header_fields = true

  tags = {
    Name = "${var.name_prefix}-alb"
  }
}

# Target group for the Python API.
resource "aws_lb_target_group" "api" {
  # checkov:skip=CKV_AWS_378:TLS terminates at the public ALB; backend HTTP is restricted to private ECS targets in development.
  name        = "${var.name_prefix}-api"
  port        = var.api_port
  protocol    = "HTTP"
  target_type = "ip"
  vpc_id      = var.vpc_id

  health_check {
    enabled             = true
    path                = var.api_health_check_path
    protocol            = "HTTP"
    matcher             = "200"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  tags = {
    Name = "${var.project_name}-${var.environment}-api-tg"
  }
}

# Target group for the Go dashboard.
resource "aws_lb_target_group" "dashboard" {
  # checkov:skip=CKV_AWS_378:TLS terminates at the public ALB; backend HTTP is restricted to private ECS targets in development.
  name        = "${var.name_prefix}-dashboard"
  port        = var.dashboard_port
  protocol    = "HTTP"
  target_type = "ip"
  vpc_id      = var.vpc_id

  health_check {
    enabled             = true
    path                = var.dashboard_health_check_path
    protocol            = "HTTP"
    matcher             = "200"
    interval            = 30
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  tags = {
    Name = "${var.project_name}-${var.environment}-dashboard-tg"
  }
}

# HTTPS listener for incoming public traffic.
resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.main.arn

  port            = 443
  protocol        = "HTTPS"
  certificate_arn = var.certificate_arn

  # Restrict connections to TLS 1.2 and newer.
  ssl_policy = "ELBSecurityPolicy-TLS13-1-2-2021-06"

  # Reject requests that do not match a configured hostname.
  default_action {
    type = "fixed-response"

    fixed_response {
      content_type = "text/plain"
      message_body = "Not Found"
      status_code  = "404"
    }
  }

  tags = {
    Name = "${var.name_prefix}-https"
  }
}

# Route dashboard requests to the Go dashboard service.
resource "aws_lb_listener_rule" "dashboard" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 100

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.dashboard.arn
  }

  condition {
    host_header {
      values = ["shrnk-dashboard.twrz.co.uk"]
    }
  }

  tags = {
    Name = "${var.name_prefix}-dashboard-rule"
  }
}

# Route requests for the public URL shortener to the Python API.
resource "aws_lb_listener_rule" "api" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 90

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.api.arn
  }

  condition {
    host_header {
      values = ["origin.shrnk.twrz.co.uk"]
    }
  }

  tags = {
    Name = "${var.name_prefix}-api-rule"
  }
}
