# Export the VPC ID for ECS, ALB and database resources
output "vpc_id" {
  description = "ID of the application VPC"
  value       = aws_vpc.main.id
}

# Export public subnet IDs for the internet-facing ALB
output "public_subnet_ids" {
  description = "IDs of the public subnets"
  value       = aws_subnet.public[*].id
}

# Export private subnet IDs for ECS, RDS and Redis
output "private_subnet_ids" {
  description = "IDs of the private subnets"
  value       = aws_subnet.private[*].id
}

# Export the VPC CIDR for networking and security group rules
output "vpc_cidr" {
  description = "IPv4 CIDR block of the VPC"
  value       = aws_vpc.main.cidr_block
}

# Export private route table IDs for future VPC endpoint configuration
output "private_route_table_ids" {
  description = "IDs of the private route tables"
  value       = aws_route_table.private[*].id
}

# Export public route table ID for networking configuration
output "public_route_table_id" {
  description = "ID of the public route table"
  value       = aws_route_table.public.id
}
