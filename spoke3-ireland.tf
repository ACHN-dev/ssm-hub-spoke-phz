#############################################################
# Spoke-vpc3 (Ireland: eu-west-1) — 192.168.0.0/16
# ZERO local VPC Endpoints!
# Uses Inter-Region Peering + Cross-Region PHZs + SSM Hybrid
# Activation to share Singapore HUB VPC's 4 endpoints (SSM + S3).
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

# Spoke3 EC2 Security Group (No Inbound, Outbound 443 -> Singapore HUB VPC only)
resource "aws_security_group" "spoke3_ec2_sg" {
  provider = aws.ireland

  name        = "${var.prefix}-spoke3-ec2-sg"
  description = "No inbound. Outbound HTTPS (443) to Singapore HUB VPC endpoints only."
  vpc_id      = aws_vpc.spoke3.id

  tags = {
    Name        = "${var.prefix}-spoke3-ec2-sg"
    environment = var.environment
  }
}

resource "aws_vpc_security_group_egress_rule" "spoke3_to_hub_https" {
  provider = aws.ireland

  security_group_id = aws_security_group.spoke3_ec2_sg.id
  cidr_ipv4         = var.hub_vpc_cidr
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "HTTPS cross-region to Singapore HUB VPC (SSM + S3 endpoints)"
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
  vpc_security_group_ids      = [aws_security_group.spoke3_ec2_sg.id]
  associate_public_ip_address = false
  # Intentionally omit iam_instance_profile so amazon-ssm-agent uses the
  # Singapore hybrid activation identity (mi-...) without EC2 identity conflict.

  metadata_options {
    http_tokens = "required"
  }

  user_data = <<-EOF
    #!/bin/bash
    exec > /var/log/user-data.log 2>&1
    set -x

    systemctl stop amazon-ssm-agent

    for i in $(seq 1 30); do
      if amazon-ssm-agent -register -y \
           -code "${aws_ssm_activation.remote_spokes.activation_code}" \
           -id "${aws_ssm_activation.remote_spokes.id}" \
           -region "${var.hub_region}"; then
        echo "SSM hybrid registration OK (attempt $i)"
        break
      fi
      echo "SSM hybrid registration failed (attempt $i), retrying in 10s..."
      sleep 10
    done

    systemctl start amazon-ssm-agent
  EOF

  tags = {
    Name        = "private-instance03-ireland"
    Spoke       = "spoke3"
    environment = var.environment
  }

  depends_on = [
    aws_route.hub_to_spoke3,
    aws_route.spoke3_to_hub,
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
