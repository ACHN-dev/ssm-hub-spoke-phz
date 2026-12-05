#############################################################
# Spoke-vpc1 (Singapore: ap-southeast-1) — 10.10.0.0/16
# Shares HUB-vpc SSM + S3 Interface Endpoints via Same-Region Peering + PHZ
#############################################################

resource "aws_vpc" "spoke1" {
  cidr_block           = var.spoke1_vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name        = "${var.prefix}-spoke1-vpc-sg"
    environment = var.environment
  }
}

resource "aws_subnet" "spoke1_private" {
  vpc_id                  = aws_vpc.spoke1.id
  cidr_block              = var.spoke1_subnet_cidr
  availability_zone       = data.aws_availability_zones.sg.names[0]
  map_public_ip_on_launch = false

  tags = {
    Name        = "${var.prefix}-spoke1-private-subnet-sg"
    environment = var.environment
  }
}

resource "aws_route_table" "spoke1_private" {
  vpc_id = aws_vpc.spoke1.id

  tags = {
    Name        = "${var.prefix}-spoke1-private-rtb-sg"
    environment = var.environment
  }
}

resource "aws_route_table_association" "spoke1_private" {
  subnet_id      = aws_subnet.spoke1_private.id
  route_table_id = aws_route_table.spoke1_private.id
}

# Same-Region VPC Peering: HUB (SG) <-> Spoke1 (SG)
resource "aws_vpc_peering_connection" "hub_to_spoke1" {
  vpc_id      = aws_vpc.hub.id
  peer_vpc_id = aws_vpc.spoke1.id
  auto_accept = true

  tags = {
    Name        = "${var.prefix}-peer-hub-spoke1-sg"
    environment = var.environment
  }
}

resource "aws_route" "hub_to_spoke1" {
  route_table_id            = aws_route_table.hub_private.id
  destination_cidr_block    = var.spoke1_vpc_cidr
  vpc_peering_connection_id = aws_vpc_peering_connection.hub_to_spoke1.id
}

resource "aws_route" "spoke1_to_hub" {
  route_table_id            = aws_route_table.spoke1_private.id
  destination_cidr_block    = var.hub_vpc_cidr
  vpc_peering_connection_id = aws_vpc_peering_connection.hub_to_spoke1.id
}

# Security Group (No Inbound, Outbound 443 -> HUB VPC only)
resource "aws_security_group" "spoke1_ec2_sg" {
  name        = "${var.prefix}-spoke1-ec2-sg"
  description = "No inbound. Outbound HTTPS (443) to Singapore HUB VPC endpoints only."
  vpc_id      = aws_vpc.spoke1.id

  tags = {
    Name        = "${var.prefix}-spoke1-ec2-sg"
    environment = var.environment
  }
}

resource "aws_vpc_security_group_egress_rule" "spoke1_to_hub_https" {
  security_group_id = aws_security_group.spoke1_ec2_sg.id
  cidr_ipv4         = var.hub_vpc_cidr
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "HTTPS outbound to Singapore HUB VPC (SSM + S3 endpoints)"
}

# Amazon Linux 2023 AMI (includes aws CLI v2 + amazon-ssm-agent)
data "aws_ami" "al2023_sg" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }

  filter {
    name   = "root-device-type"
    values = ["ebs"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }
}

resource "aws_instance" "spoke1" {
  ami                         = data.aws_ami.al2023_sg.id
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.spoke1_private.id
  private_ip                  = "10.10.1.201"
  iam_instance_profile        = aws_iam_instance_profile.spoke_ssm_profile.name
  vpc_security_group_ids      = [aws_security_group.spoke1_ec2_sg.id]
  associate_public_ip_address = false

  metadata_options {
    http_tokens = "required"
  }

  tags = {
    Name        = "private-instance01-singapore"
    Spoke       = "spoke1"
    environment = var.environment
  }

  depends_on = [
    aws_route.hub_to_spoke1,
    aws_route.spoke1_to_hub,
    aws_vpc_endpoint.hub_ssm,
    aws_vpc_endpoint.hub_ssm_messages,
    aws_vpc_endpoint.hub_ec2_messages,
    aws_vpc_endpoint.hub_s3_interface,
    aws_route53_record.ssm,
    aws_route53_record.ssm_messages,
    aws_route53_record.ec2_messages,
    aws_route53_record.s3_apex,
    aws_route53_record.s3_wildcard
  ]
}
