#############################################################
# Spoke-vpc2 (Japan: ap-northeast-1) — 172.16.0.0/16
# ZERO local VPC Endpoints!
# Uses Inter-Region Peering + Cross-Region PHZs + SSM Hybrid
# Activation to share Singapore HUB VPC's 4 endpoints (SSM + S3).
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

# Spoke2 EC2 Security Group (No Inbound, Outbound 443 -> Singapore HUB VPC only)
resource "aws_security_group" "spoke2_ec2_sg" {
  provider = aws.tokyo

  name        = "${var.prefix}-spoke2-ec2-sg"
  description = "No inbound. Outbound HTTPS (443) to Singapore HUB VPC endpoints only."
  vpc_id      = aws_vpc.spoke2.id

  tags = {
    Name        = "${var.prefix}-spoke2-ec2-sg"
    environment = var.environment
  }
}

resource "aws_vpc_security_group_egress_rule" "spoke2_to_hub_https" {
  provider = aws.tokyo

  security_group_id = aws_security_group.spoke2_ec2_sg.id
  cidr_ipv4         = var.hub_vpc_cidr
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "HTTPS cross-region to Singapore HUB VPC (SSM + S3 endpoints)"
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
  vpc_security_group_ids      = [aws_security_group.spoke2_ec2_sg.id]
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
    Name        = "private-instance02-japan"
    Spoke       = "spoke2"
    environment = var.environment
  }

  depends_on = [
    aws_route.hub_to_spoke2,
    aws_route.spoke2_to_hub,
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
