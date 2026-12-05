#############################################################
# Security Group for Centralized Interface VPC Endpoints
#############################################################

resource "aws_security_group" "hub_vpce_sg" {
  name        = "${var.prefix}-hub-vpce-sg"
  description = "Allow HTTPS (443) from HUB and Spoke VPCs to centralized Interface Endpoints"
  vpc_id      = aws_vpc.hub.id

  tags = {
    Name        = "${var.prefix}-hub-vpce-sg"
    environment = var.environment
  }
}

resource "aws_vpc_security_group_ingress_rule" "vpce_from_hub" {
  security_group_id = aws_security_group.hub_vpce_sg.id
  cidr_ipv4         = var.hub_vpc_cidr
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "HTTPS from HUB VPC"
}

resource "aws_vpc_security_group_ingress_rule" "vpce_from_spokes" {
  for_each = var.spokes

  security_group_id = aws_security_group.hub_vpce_sg.id
  cidr_ipv4         = each.value.vpc_cidr
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "HTTPS from ${each.key} VPC (${each.value.vpc_cidr})"
}

#############################################################
# Centralized Interface VPC Endpoints in HUB VPC
# (private_dns_enabled = false so Route 53 PHZs can be shared)
#############################################################

resource "aws_vpc_endpoint" "ssm" {
  vpc_id              = aws_vpc.hub.id
  service_name        = "com.amazonaws.${var.region}.ssm"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.hub_private.id]
  security_group_ids  = [aws_security_group.hub_vpce_sg.id]
  private_dns_enabled = false

  tags = {
    Name        = "${var.prefix}-hub-ssm-vpce"
    environment = var.environment
  }
}

resource "aws_vpc_endpoint" "ssm_messages" {
  vpc_id              = aws_vpc.hub.id
  service_name        = "com.amazonaws.${var.region}.ssmmessages"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.hub_private.id]
  security_group_ids  = [aws_security_group.hub_vpce_sg.id]
  private_dns_enabled = false

  tags = {
    Name        = "${var.prefix}-hub-ssmmessages-vpce"
    environment = var.environment
  }
}

resource "aws_vpc_endpoint" "ec2_messages" {
  vpc_id              = aws_vpc.hub.id
  service_name        = "com.amazonaws.${var.region}.ec2messages"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.hub_private.id]
  security_group_ids  = [aws_security_group.hub_vpce_sg.id]
  private_dns_enabled = false

  tags = {
    Name        = "${var.prefix}-hub-ec2messages-vpce"
    environment = var.environment
  }
}

# S3 Interface Endpoint (unlike Gateway Endpoint, can be shared across peered VPCs)
resource "aws_vpc_endpoint" "s3_interface" {
  vpc_id              = aws_vpc.hub.id
  service_name        = "com.amazonaws.${var.region}.s3"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = [aws_subnet.hub_private.id]
  security_group_ids  = [aws_security_group.hub_vpce_sg.id]
  private_dns_enabled = false

  tags = {
    Name        = "${var.prefix}-hub-s3-interface-vpce"
    environment = var.environment
  }
}
