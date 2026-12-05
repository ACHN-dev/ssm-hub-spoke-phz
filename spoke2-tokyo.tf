#############################################################
# Spoke-vpc2 (Japan: ap-northeast-1) — 172.16.0.0/16
# - Local Tokyo SSM Endpoints for SSM Session Manager (regional)
# - Inter-Region Peering + Cross-Region PHZ to Singapore HUB S3 Endpoint
#############################################################

data "aws_availability_zones" "tokyo" {
  provider = aws.tokyo
  state    = "available"
  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

resource "aws_vpc" "spoke2" {
  provider = aws.tokyo

  cidr_block           = var.spoke2_vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name        = "${var.prefix}-spoke2-vpc-tokyo"
    environment = var.environment
  }
}

resource "aws_subnet" "spoke2_private" {
  provider = aws.tokyo

  vpc_id                  = aws_vpc.spoke2.id
  cidr_block              = var.spoke2_subnet_cidr
  availability_zone       = data.aws_availability_zones.tokyo.names[0]
  map_public_ip_on_launch = false

  tags = {
    Name        = "${var.prefix}-spoke2-private-subnet-tokyo"
    environment = var.environment
  }
}

resource "aws_route_table" "spoke2_private" {
  provider = aws.tokyo
  vpc_id   = aws_vpc.spoke2.id

  tags = {
    Name        = "${var.prefix}-spoke2-private-rtb-tokyo"
    environment = var.environment
  }
}

resource "aws_route_table_association" "spoke2_private" {
  provider = aws.tokyo

  subnet_id      = aws_subnet.spoke2_private.id
  route_table_id = aws_route_table.spoke2_private.id
}

# Inter-Region VPC Peering: HUB (Singapore) <-> Spoke2 (Tokyo)
resource "aws_vpc_peering_connection" "hub_to_spoke2" {
  vpc_id      = aws_vpc.hub.id
  peer_vpc_id = aws_vpc.spoke2.id
  peer_region = var.tokyo_region
  auto_accept = false

  tags = {
    Name        = "${var.prefix}-peer-hub-sg-to-spoke2-tokyo"
    environment = var.environment
  }
}

resource "aws_vpc_peering_connection_accepter" "spoke2_accept" {
  provider = aws.tokyo

  vpc_peering_connection_id = aws_vpc_peering_connection.hub_to_spoke2.id
  auto_accept               = true

  tags = {
    Name        = "${var.prefix}-peer-spoke2-tokyo-accepter"
    environment = var.environment
  }
}

resource "aws_route" "hub_to_spoke2" {
  route_table_id            = aws_route_table.hub_private.id
  destination_cidr_block    = var.spoke2_vpc_cidr
  vpc_peering_connection_id = aws_vpc_peering_connection.hub_to_spoke2.id

  depends_on = [aws_vpc_peering_connection_accepter.spoke2_accept]
}

resource "aws_route" "spoke2_to_hub" {
  provider = aws.tokyo

  route_table_id            = aws_route_table.spoke2_private.id
  destination_cidr_block    = var.hub_vpc_cidr
  vpc_peering_connection_id = aws_vpc_peering_connection.hub_to_spoke2.id

  depends_on = [aws_vpc_peering_connection_accepter.spoke2_accept]
}

# Local Tokyo SSM Interface Endpoints (SSM control plane is regional)
resource "aws_security_group" "spoke2_vpce_sg" {
  provider = aws.tokyo

  name        = "${var.prefix}-spoke2-ssm-vpce-sg"
  description = "Allow HTTPS (443) from Spoke2 VPC to local Tokyo SSM endpoints"
  vpc_id      = aws_vpc.spoke2.id

  tags = {
    Name        = "${var.prefix}-spoke2-ssm-vpce-sg"
    environment = var.environment
  }
}

resource "aws_vpc_security_group_ingress_rule" "spoke2_vpce_https" {
  provider = aws.tokyo

  security_group_id = aws_security_group.spoke2_vpce_sg.id
  cidr_ipv4         = var.spoke2_vpc_cidr
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "HTTPS from Spoke2 VPC (Tokyo)"
}

resource "aws_vpc_endpoint" "spoke2_ssm" {
  provider = aws.tokyo

  vpc_id              = aws_vpc.spoke2.id
  service_name        = "com.amazonaws.${var.tokyo_region}.ssm"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.spoke2_private.id]
  security_group_ids  = [aws_security_group.spoke2_vpce_sg.id]
  private_dns_enabled = true

  tags = {
    Name        = "${var.prefix}-spoke2-ssm-vpce-tokyo"
    environment = var.environment
  }
}

resource "aws_vpc_endpoint" "spoke2_ssm_messages" {
  provider = aws.tokyo

  vpc_id              = aws_vpc.spoke2.id
  service_name        = "com.amazonaws.${var.tokyo_region}.ssmmessages"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.spoke2_private.id]
  security_group_ids  = [aws_security_group.spoke2_vpce_sg.id]
  private_dns_enabled = true

  tags = {
    Name        = "${var.prefix}-spoke2-ssmmessages-vpce-tokyo"
    environment = var.environment
  }
}

resource "aws_vpc_endpoint" "spoke2_ec2_messages" {
  provider = aws.tokyo

  vpc_id              = aws_vpc.spoke2.id
  service_name        = "com.amazonaws.${var.tokyo_region}.ec2messages"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.spoke2_private.id]
  security_group_ids  = [aws_security_group.spoke2_vpce_sg.id]
  private_dns_enabled = true

  tags = {
    Name        = "${var.prefix}-spoke2-ec2messages-vpce-tokyo"
    environment = var.environment
  }
}

# Spoke2 EC2 Security Group
resource "aws_security_group" "spoke2_ec2_sg" {
  provider = aws.tokyo

  name        = "${var.prefix}-spoke2-ec2-sg"
  description = "No inbound. Outbound 443 to Tokyo SSM endpoints and Singapore HUB S3 endpoint."
  vpc_id      = aws_vpc.spoke2.id

  tags = {
    Name        = "${var.prefix}-spoke2-ec2-sg"
    environment = var.environment
  }
}

resource "aws_vpc_security_group_egress_rule" "spoke2_to_local_ssm" {
  provider = aws.tokyo

  security_group_id            = aws_security_group.spoke2_ec2_sg.id
  referenced_security_group_id = aws_security_group.spoke2_vpce_sg.id
  from_port                    = 443
  to_port                      = 443
  ip_protocol                  = "tcp"
  description                  = "HTTPS to local Tokyo SSM endpoints"
}

resource "aws_vpc_security_group_egress_rule" "spoke2_to_hub_s3" {
  provider = aws.tokyo

  security_group_id = aws_security_group.spoke2_ec2_sg.id
  cidr_ipv4         = var.hub_vpc_cidr
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "HTTPS cross-region to Singapore HUB S3 Interface Endpoint"
}

data "aws_ami" "al2023_tokyo" {
  provider    = aws.tokyo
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

resource "aws_instance" "spoke2" {
  provider = aws.tokyo

  ami                         = data.aws_ami.al2023_tokyo.id
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.spoke2_private.id
  private_ip                  = "172.16.1.201"
  iam_instance_profile        = aws_iam_instance_profile.spoke_ssm_profile.name
  vpc_security_group_ids      = [aws_security_group.spoke2_ec2_sg.id]
  associate_public_ip_address = false

  tags = {
    Name        = "private-instance02-japan"
    Spoke       = "spoke2"
    environment = var.environment
  }

  depends_on = [
    aws_route.hub_to_spoke2,
    aws_route.spoke2_to_hub,
    aws_vpc_endpoint.spoke2_ssm,
    aws_vpc_endpoint.spoke2_ssm_messages,
    aws_vpc_endpoint.spoke2_ec2_messages,
    aws_vpc_endpoint.hub_s3_interface,
    aws_route53_record.s3_apex,
    aws_route53_record.s3_wildcard
  ]
}
