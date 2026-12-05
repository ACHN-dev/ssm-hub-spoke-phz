#############################################################
# VPC Peering: HUB VPC <-> Spoke VPCs (Free, Zero TGW Cost)
#############################################################

resource "aws_vpc_peering_connection" "hub_to_spoke" {
  for_each = var.spokes

  vpc_id      = aws_vpc.hub.id
  peer_vpc_id = aws_vpc.spoke[each.key].id
  auto_accept = true

  tags = {
    Name        = "${var.prefix}-peer-hub-${each.key}"
    environment = var.environment
  }
}

# Route from HUB VPC -> each Spoke VPC
resource "aws_route" "hub_to_spoke" {
  for_each = var.spokes

  route_table_id            = aws_route_table.hub_private.id
  destination_cidr_block    = each.value.vpc_cidr
  vpc_peering_connection_id = aws_vpc_peering_connection.hub_to_spoke[each.key].id
}

# Route from each Spoke VPC -> HUB VPC
resource "aws_route" "spoke_to_hub" {
  for_each = var.spokes

  route_table_id            = aws_route_table.spoke_private[each.key].id
  destination_cidr_block    = var.hub_vpc_cidr
  vpc_peering_connection_id = aws_vpc_peering_connection.hub_to_spoke[each.key].id
}
