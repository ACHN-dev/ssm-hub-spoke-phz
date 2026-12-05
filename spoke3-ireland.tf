#############################################################
# Spoke-vpc3 (Ireland: eu-west-1) — 192.168.0.0/16
# - Local Ireland SSM Endpoints for SSM Session Manager (regional)
# - Inter-Region Peering + Cross-Region PHZ to Singapore HUB S3 Endpoint
#############################################################

data "aws_availability_zones" "ireland" {
  provider = aws.ireland
  state    = "available"
  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

resource "aws_vpc" "spoke3" {
  provider = aws.ireland

  cidr_block           = var.spoke3_vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name        = "${var.prefix}-spoke3-vpc-ireland"
    environment = var.environment
  }
}

resource "aws_subnet" "spoke3_private" {
  provider = aws.ireland

  vpc_id                  = aws_vpc.spoke3.id
  cidr_block              = var.spoke3_subnet_cidr
  availability_zone       = data.aws_availability_zones.ireland.names[0]
  map_public_ip_on_launch = false

  tags = {
    Name        = "${var.prefix}-spoke3-private-subnet-ireland"
    environment = var.environment
  }
}

resource "aws_route_table" "spoke3_private" {
  provider = aws.ireland
  vpc_id   = aws_vpc.spoke3.id

  tags = {
    Name        = "${var.prefix}-spoke3-private-rtb-ireland"
    environment = var.environment
  }
}

resource "aws_route_table_association" "spoke3_private" {
  provider = aws.ireland

  subnet_id      = aws_subnet.spoke3_private.id
  route_table_id = aws_route_table.spoke3_private.id
}

# Inter-Region VPC Peering: HUB (Singapore) <-> Spoke3 (Ireland)
resource "aws_vpc_peering_connection" "hub_to_spoke3" {
  vpc_id      = aws_vpc.hub.id
  peer_vpc_id = aws_vpc.spoke3.id
  peer_region = var.ireland_region
  auto_accept = false

  tags = {
    Name        = "${var.prefix}-peer-hub-sg-to-spoke3-ireland"
    environment = var.environment
  }
}

resource "aws_vpc_peering_connection_accepter" "spoke3_accept" {
  provider = aws.ireland

  vpc_peering_connection_id = aws_vpc_peering_connection.hub_to_spoke3.id
  auto_accept               = true

  tags = {
    Name        = "${var.prefix}-peer-spoke3-ireland-accepter"
    environment = var.environment
  }
}

resource "aws_route" "hub_to_spoke3" {
  route_table_id            = aws_route_table.hub_private.id
  destination_cidr_block    = var.spoke3_vpc_cidr
  vpc_peering_connection_id = aws_vpc_peering_connection.hub_to_spoke3.id

  depends_on = [aws_vpc_peering_connection_accepter.spoke3_accept]
}

resource "aws_route" "spoke3_to_hub" {
  provider = aws.ireland

  route_table_id            = aws_route_table.spoke3_private.id
  destination_cidr_block    = var.hub_vpc_cidr
  vpc_peering_connection_id = aws_vpc_peering_connection.hub_to_spoke3.id

  depends_on = [aws_vpc_peering_connection_accepter.spoke3_accept]
}

# Local Ireland SSM Interface Endpoints (SSM control plane is regional)
resource "aws_security_group" "spoke3_vpce_sg" {
  provider = aws.ireland

  name        = "${var.prefix}-spoke3-ssm-vpce-sg"
  description = "Allow HTTPS (443) from Spoke3 VPC to local Ireland SSM endpoints"
  vpc_id      = aws_vpc.spoke3.id

  tags = {
    Name        = "${var.prefix}-spoke3-ssm-vpce-sg"
    environment = var.environment
  }
}

resource "aws_vpc_security_group_ingress_rule" "spoke3_vpce_https" {
  provider = aws.ireland

  security_group_id = aws_security_group.spoke3_vpce_sg.id
  cidr_ipv4         = var.spoke3_vpc_cidr
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "HTTPS from Spoke3 VPC (Ireland)"
}

resource "aws_vpc_endpoint" "spoke3_ssm" {
  provider = aws.ireland

  vpc_id              = aws_vpc.spoke3.id
  service_name        = "com.amazonaws.${var.ireland_region}.ssm"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.spoke3_private.id]
  security_group_ids  = [aws_security_group.spoke3_vpce_sg.id]
  private_dns_enabled = true

  tags = {
    Name        = "${var.prefix}-spoke3-ssm-vpce-ireland"
    environment = var.environment
  }
}

resource "aws_vpc_endpoint" "spoke3_ssm_messages" {
  provider = aws.ireland

  vpc_id              = aws_vpc.spoke3.id
  service_name        = "com.amazonaws.${var.ireland_region}.ssmmessages"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.spoke3_private.id]
  security_group_ids  = [aws_security_group.spoke3_vpce_sg.id]
  private_dns_enabled = true

  tags = {
    Name        = "${var.prefix}-spoke3-ssmmessages-vpce-ireland"
    environment = var.environment
  }
}

resource "aws_vpc_endpoint" "spoke3_ec2_messages" {
  provider = aws.ireland

  vpc_id              = aws_vpc.spoke3.id
  service_name        = "com.amazonaws.${var.ireland_region}.ec2messages"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.spoke3_private.id]
  security_group_ids  = [aws_security_group.spoke3_vpce_sg.id]
  private_dns_enabled = true

  tags = {
    Name        = "${var.prefix}-spoke3-ec2messages-vpce-ireland"
    environment = var.environment
  }
}

# Spoke3 EC2 Security Group
resource "aws_security_group" "spoke3_ec2_sg" {
  provider = aws.ireland

  name        = "${var.prefix}-spoke3-ec2-sg"
  description = "No inbound. Outbound 443 to Ireland SSM endpoints and Singapore HUB S3 endpoint."
  vpc_id      = aws_vpc.spoke3.id

  tags = {
    Name        = "${var.prefix}-spoke3-ec2-sg"
    environment = var.environment
  }
}

resource "aws_vpc_security_group_egress_rule" "spoke3_to_local_ssm" {
  provider = aws.ireland

  security_group_id            = aws_security_group.spoke3_ec2_sg.id
  referenced_security_group_id = aws_security_group.spoke3_vpce_sg.id
  from_port                    = 443
  to_port                      = 443
  ip_protocol                  = "tcp"
  description                  = "HTTPS to local Ireland SSM endpoints"
}

resource "aws_vpc_security_group_egress_rule" "spoke3_to_hub_s3" {
  provider = aws.ireland

  security_group_id = aws_security_group.spoke3_ec2_sg.id
  cidr_ipv4         = var.hub_vpc_cidr
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "HTTPS cross-region to Singapore HUB S3 Interface Endpoint"
}

data "aws_ami" "al2023_ireland" {
  provider    = aws.ireland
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

resource "aws_instance" "spoke3" {
  provider = aws.ireland

  ami                         = data.aws_ami.al2023_ireland.id
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.spoke3_private.id
  private_ip                  = "192.168.1.201"
  iam_instance_profile        = aws_iam_instance_profile.spoke_ssm_profile.name
  vpc_security_group_ids      = [aws_security_group.spoke3_ec2_sg.id]
  associate_public_ip_address = false

  tags = {
    Name        = "private-instance03-ireland"
    Spoke       = "spoke3"
    environment = var.environment
  }

  depends_on = [
    aws_route.hub_to_spoke3,
    aws_route.spoke3_to_hub,
    aws_vpc_endpoint.spoke3_ssm,
    aws_vpc_endpoint.spoke3_ssm_messages,
    aws_vpc_endpoint.spoke3_ec2_messages,
    aws_vpc_endpoint.hub_s3_interface,
    aws_route53_record.s3_apex,
    aws_route53_record.s3_wildcard
  ]
}
