#############################################################
# HUB VPC (Singapore: ap-southeast-1)
#############################################################

data "aws_caller_identity" "current" {}

data "aws_availability_zones" "sg" {
  state = "available"
  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

resource "aws_vpc" "hub" {
  cidr_block           = var.hub_vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name        = "${var.prefix}-hub-vpc-sg"
    environment = var.environment
  }
}

resource "aws_subnet" "hub_private" {
  vpc_id                  = aws_vpc.hub.id
  cidr_block              = var.hub_subnet_cidr
  availability_zone       = data.aws_availability_zones.sg.names[0]
  map_public_ip_on_launch = false

  tags = {
    Name        = "${var.prefix}-hub-private-subnet-sg"
    environment = var.environment
  }
}

resource "aws_route_table" "hub_private" {
  vpc_id = aws_vpc.hub.id

  tags = {
    Name        = "${var.prefix}-hub-private-rtb-sg"
    environment = var.environment
  }
}

resource "aws_route_table_association" "hub_private" {
  subnet_id      = aws_subnet.hub_private.id
  route_table_id = aws_route_table.hub_private.id
}

#############################################################
# Security Group for HUB Interface Endpoints
#############################################################

resource "aws_security_group" "hub_vpce_sg" {
  name        = "${var.prefix}-hub-vpce-sg"
  description = "Allow HTTPS (443) from HUB and all 3 Multi-Region Spoke VPCs"
  vpc_id      = aws_vpc.hub.id

  tags = {
    Name        = "${var.prefix}-hub-vpce-sg"
    environment = var.environment
  }
}

locals {
  hub_allowed_cidrs = {
    hub    = var.hub_vpc_cidr
    spoke1 = var.spoke1_vpc_cidr
    spoke2 = var.spoke2_vpc_cidr
    spoke3 = var.spoke3_vpc_cidr
  }
}

resource "aws_vpc_security_group_ingress_rule" "hub_vpce_https" {
  for_each = local.hub_allowed_cidrs

  security_group_id = aws_security_group.hub_vpce_sg.id
  cidr_ipv4         = each.value
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "HTTPS from ${each.key} (${each.value})"
}

#############################################################
# Centralized Interface Endpoints in HUB VPC (Singapore)
# private_dns_enabled = false so Route 53 PHZs can be shared
#############################################################

resource "aws_vpc_endpoint" "hub_ssm" {
  vpc_id              = aws_vpc.hub.id
  service_name        = "com.amazonaws.${var.hub_region}.ssm"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.hub_private.id]
  security_group_ids  = [aws_security_group.hub_vpce_sg.id]
  private_dns_enabled = false

  tags = {
    Name        = "${var.prefix}-hub-ssm-vpce"
    environment = var.environment
  }
}

resource "aws_vpc_endpoint" "hub_ssm_messages" {
  vpc_id              = aws_vpc.hub.id
  service_name        = "com.amazonaws.${var.hub_region}.ssmmessages"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.hub_private.id]
  security_group_ids  = [aws_security_group.hub_vpce_sg.id]
  private_dns_enabled = false

  tags = {
    Name        = "${var.prefix}-hub-ssmmessages-vpce"
    environment = var.environment
  }
}

resource "aws_vpc_endpoint" "hub_ec2_messages" {
  vpc_id              = aws_vpc.hub.id
  service_name        = "com.amazonaws.${var.hub_region}.ec2messages"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.hub_private.id]
  security_group_ids  = [aws_security_group.hub_vpce_sg.id]
  private_dns_enabled = false

  tags = {
    Name        = "${var.prefix}-hub-ec2messages-vpce"
    environment = var.environment
  }
}

# Cross-Region shared S3 Interface Endpoint (reached by SG, Tokyo, and Ireland)
resource "aws_vpc_endpoint" "hub_s3_interface" {
  vpc_id              = aws_vpc.hub.id
  service_name        = "com.amazonaws.${var.hub_region}.s3"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.hub_private.id]
  security_group_ids  = [aws_security_group.hub_vpce_sg.id]
  private_dns_enabled = false

  tags = {
    Name        = "${var.prefix}-hub-s3-interface-vpce"
    environment = var.environment
  }
}

#############################################################
# Demo S3 Bucket in Singapore (hellocloud.txt)
#############################################################

resource "aws_s3_bucket" "demo" {
  bucket        = "${var.prefix}-demo-${data.aws_caller_identity.current.account_id}-${var.hub_region}"
  force_destroy = true

  tags = {
    Name        = "${var.prefix}-demo-bucket"
    environment = var.environment
  }
}

resource "aws_s3_bucket_public_access_block" "demo" {
  bucket = aws_s3_bucket.demo.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_object" "hellocloud" {
  bucket  = aws_s3_bucket.demo.id
  key     = "hellocloud.txt"
  content = "Hello from Singapore (${var.hub_region}) S3 accessed privately via Cross-Region HUB S3 Interface Endpoint!\n"
}
