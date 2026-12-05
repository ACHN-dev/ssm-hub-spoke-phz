#############################################################
# Route 53 Private Hosted Zones (Associated with ALL 4 VPCs
# across Singapore, Tokyo, and Ireland)
#############################################################

locals {
  all_vpcs = {
    hub = {
      vpc_id     = aws_vpc.hub.id
      vpc_region = var.hub_region
    }
    spoke1 = {
      vpc_id     = aws_vpc.spoke1.id
      vpc_region = var.hub_region
    }
    spoke2 = {
      vpc_id     = aws_vpc.spoke2.id
      vpc_region = var.tokyo_region
    }
    spoke3 = {
      vpc_id     = aws_vpc.spoke3.id
      vpc_region = var.ireland_region
    }
  }
}

# 1. SSM PHZ (Singapore HUB + Spoke1 SG + Spoke2 Tokyo + Spoke3 Ireland)
resource "aws_route53_zone" "ssm" {
  name = "ssm.${var.hub_region}.amazonaws.com"

  dynamic "vpc" {
    for_each = local.all_vpcs
    content {
      vpc_id     = vpc.value.vpc_id
      vpc_region = vpc.value.vpc_region
    }
  }

  tags = {
    Name        = "${var.prefix}-ssm-phz"
    environment = var.environment
  }
}

resource "aws_route53_record" "ssm" {
  zone_id = aws_route53_zone.ssm.zone_id
  name    = "ssm.${var.hub_region}.amazonaws.com"
  type    = "A"

  alias {
    name                   = aws_vpc_endpoint.hub_ssm.dns_entry[0].dns_name
    zone_id                = aws_vpc_endpoint.hub_ssm.dns_entry[0].hosted_zone_id
    evaluate_target_health = false
  }
}

# 2. SSM Messages PHZ (All 3 Regions)
resource "aws_route53_zone" "ssm_messages" {
  name = "ssmmessages.${var.hub_region}.amazonaws.com"

  dynamic "vpc" {
    for_each = local.all_vpcs
    content {
      vpc_id     = vpc.value.vpc_id
      vpc_region = vpc.value.vpc_region
    }
  }

  tags = {
    Name        = "${var.prefix}-ssmmessages-phz"
    environment = var.environment
  }
}

resource "aws_route53_record" "ssm_messages" {
  zone_id = aws_route53_zone.ssm_messages.zone_id
  name    = "ssmmessages.${var.hub_region}.amazonaws.com"
  type    = "A"

  alias {
    name                   = aws_vpc_endpoint.hub_ssm_messages.dns_entry[0].dns_name
    zone_id                = aws_vpc_endpoint.hub_ssm_messages.dns_entry[0].hosted_zone_id
    evaluate_target_health = false
  }
}

# 3. EC2 Messages PHZ (All 3 Regions)
resource "aws_route53_zone" "ec2_messages" {
  name = "ec2messages.${var.hub_region}.amazonaws.com"

  dynamic "vpc" {
    for_each = local.all_vpcs
    content {
      vpc_id     = vpc.value.vpc_id
      vpc_region = vpc.value.vpc_region
    }
  }

  tags = {
    Name        = "${var.prefix}-ec2messages-phz"
    environment = var.environment
  }
}

resource "aws_route53_record" "ec2_messages" {
  zone_id = aws_route53_zone.ec2_messages.zone_id
  name    = "ec2messages.${var.hub_region}.amazonaws.com"
  type    = "A"

  alias {
    name                   = aws_vpc_endpoint.hub_ec2_messages.dns_entry[0].dns_name
    zone_id                = aws_vpc_endpoint.hub_ec2_messages.dns_entry[0].hosted_zone_id
    evaluate_target_health = false
  }
}

# 4. S3 PHZ (All 3 Regions — apex + wildcard)
resource "aws_route53_zone" "s3" {
  name = "s3.${var.hub_region}.amazonaws.com"

  dynamic "vpc" {
    for_each = local.all_vpcs
    content {
      vpc_id     = vpc.value.vpc_id
      vpc_region = vpc.value.vpc_region
    }
  }

  tags = {
    Name        = "${var.prefix}-s3-cross-region-phz"
    environment = var.environment
  }
}

resource "aws_route53_record" "s3_apex" {
  zone_id = aws_route53_zone.s3.zone_id
  name    = "s3.${var.hub_region}.amazonaws.com"
  type    = "A"

  alias {
    name                   = trimprefix(aws_vpc_endpoint.hub_s3_interface.dns_entry[0].dns_name, "*.")
    zone_id                = aws_vpc_endpoint.hub_s3_interface.dns_entry[0].hosted_zone_id
    evaluate_target_health = false
  }
}

resource "aws_route53_record" "s3_wildcard" {
  zone_id = aws_route53_zone.s3.zone_id
  name    = "*.s3.${var.hub_region}.amazonaws.com"
  type    = "A"

  alias {
    name                   = trimprefix(aws_vpc_endpoint.hub_s3_interface.dns_entry[0].dns_name, "*.")
    zone_id                = aws_vpc_endpoint.hub_s3_interface.dns_entry[0].hosted_zone_id
    evaluate_target_health = false
  }
}
