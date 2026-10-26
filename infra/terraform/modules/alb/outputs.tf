# ARN of the Application Load Balancer.
output "alb_arn" {
  description = "ARN of the Application Load Balancer"
  value       = aws_lb.main.arn
}

# AWS-generated ALB DNS name.
# Route 53 alias records will point to this load balancer.
output "alb_dns_name" {
  description = "DNS name of the Application Load Balancer"
  value       = aws_lb.main.dns_name
}

# Hosted zone ID associated with the ALB.
# Required for Route 53 alias records.
output "alb_zone_id" {
  description = "Canonical hosted zone ID of the ALB"
  value       = aws_lb.main.zone_id
}

# Security group ID used by the ALB.
# ECS task security groups will allow inbound traffic from this group.
output "alb_security_group_id" {
  description = "Security group ID of the Application Load Balancer"
  value       = aws_security_group.alb.id
}

# API target group ARN.
output "api_target_group_arn" {
  description = "ARN of the Python API target group"
  value       = aws_lb_target_group.api.arn
}

# Dashboard target group ARN.
output "dashboard_target_group_arn" {
  description = "ARN of the Go dashboard target group"
  value       = aws_lb_target_group.dashboard.arn
}

# HTTPS listener ARN.
output "https_listener_arn" {
  description = "ARN of the ALB HTTPS listener"
  value       = aws_lb_listener.https.arn
}
