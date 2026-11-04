# Create the VPC that will host the ECS application
resource "aws_vpc" "main" {
  cidr_block = var.vpc_cidr

  # Enable internal DNS resolution for AWS services and ECS tasks
  enable_dns_support   = true
  enable_dns_hostnames = true

  # Identify the VPC in the AWS console
  tags = {
    Name = "${var.project_name}-${var.environment}-vpc"
  }
}

# Restrict the VPC default security group to deny all traffic.
resource "aws_default_security_group" "default" {
  vpc_id = aws_vpc.main.id

  # Do not allow inbound connections.
  ingress = []

  # Do not allow outbound connections.
  egress = []

  tags = {
    Name = "${var.project_name}-${var.environment}-default-sg"
  }
}

# Create public subnets across two Availability Zones
resource "aws_subnet" "public" {
  count = length(var.public_subnet_cidrs)

  vpc_id            = aws_vpc.main.id
  cidr_block        = var.public_subnet_cidrs[count.index]
  availability_zone = var.availability_zones[count.index]

  # Allow public IP assignment for resources launched in public subnegrep 'cidr_block =' infra/terraform/modules/vpc/main.tfts
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.project_name}-${var.environment}-public-${count.index + 1}"
  }
}

# Create private subnets for ECS and backend infrastructure
resource "aws_subnet" "private" {
  count = length(var.private_subnet_cidrs)

  vpc_id            = aws_vpc.main.id
  cidr_block        = var.private_subnet_cidrs[count.index]
  availability_zone = var.availability_zones[count.index]

  # Prevent automatic public IP assignment
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.project_name}-${var.environment}-private-${count.index + 1}"
  }
}

# Attach an Internet Gateway to the VPC for public internet connectivity
resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-${var.environment}-igw"
  }
}

# Create a route table for the public subnets
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  # Route outbound internet traffic through the Internet Gateway
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = {
    Name = "${var.project_name}-${var.environment}-public-rt"
  }
}

# Associate both public subnets with the public route table
resource "aws_route_table_association" "public" {
  count = length(aws_subnet.public)

  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# Create a private route table for each Availability Zone
resource "aws_route_table" "private" {
  count = length(aws_subnet.private)

  vpc_id = aws_vpc.main.id

  # No default internet route or NAT Gateway is configured
  # AWS automatically adds the local VPC route

  tags = {
    Name = "${var.project_name}-${var.environment}-private-rt-${count.index + 1}"
  }
}

# Associate each private subnet with its corresponding route table
resource "aws_route_table_association" "private" {
  count = length(aws_subnet.private)

  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private[count.index].id
}
