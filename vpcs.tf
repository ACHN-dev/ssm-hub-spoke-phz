data "aws_availability_zones" "available" {
  state = "available"
  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

#############################################################
# HUB VPC (Centralized VPC Interface Endpoints)
#############################################################

resource "aws_vpc" "hub" {
  cidr_block           = var.hub_vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name        = "${var.prefix}-hub-vpc"
    environment = var.environment
  }
}

resource "aws_subnet" "hub_private" {
  vpc_id                  = aws_vpc.hub.id
  cidr_block              = var.hub_private_subnet_cidr
  availability_zone       = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = false

  tags = {
    Name        = "${var.prefix}-hub-private-subnet"
    environment = var.environment
  }
}

resource "aws_route_table" "hub_private" {
  vpc_id = aws_vpc.hub.id

  tags = {
    Name        = "${var.prefix}-hub-private-rtb"
    environment = var.environment
  }
}

resource "aws_route_table_association" "hub_private" {
  subnet_id      = aws_subnet.hub_private.id
  route_table_id = aws_route_table.hub_private.id
}

#############################################################
# Spoke VPCs (1, 2, 3 - Isolated, No IGW, No NAT)
#############################################################

resource "aws_vpc" "spoke" {
  for_each = var.spokes

  cidr_block           = each.value.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name        = "${var.prefix}-${each.key}-vpc"
    environment = var.environment
  }
}

resource "aws_subnet" "spoke_private" {
  for_each = var.spokes

  vpc_id                  = aws_vpc.spoke[each.key].id
  cidr_block              = each.value.subnet_cidr
  availability_zone       = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = false

  tags = {
    Name        = "${var.prefix}-${each.key}-private-subnet"
    environment = var.environment
  }
}

resource "aws_route_table" "spoke_private" {
  for_each = var.spokes

  vpc_id = aws_vpc.spoke[each.key].id

  tags = {
    Name        = "${var.prefix}-${each.key}-private-rtb"
    environment = var.environment
  }
}

resource "aws_route_table_association" "spoke_private" {
  for_each = var.spokes

  subnet_id      = aws_subnet.spoke_private[each.key].id
  route_table_id = aws_route_table.spoke_private[each.key].id
}
