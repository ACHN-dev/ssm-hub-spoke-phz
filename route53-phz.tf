#############################################################
# Route 53 Private Hosted Zones (Shared across HUB + Spokes)
#############################################################

locals {
  phz_vpc_ids = concat(
    [aws_vpc.hub.id],
    [for k in sort(keys(var.spokes)) : aws_vpc.spoke[k].id]
  )
}

# 1. SSM PHZ
resource "aws_route53_zone" "ssm" {
  name = "ssm.${var.region}.amazonaws.com"

  dynamic "vpc" {
    for_each = toset(local.phz_vpc_ids)
    content {
      vpc_id = vpc.value
    }
  }

  tags = {
    Name        = "${var.prefix}-ssm-phz"
    environment = var.environment
  }
}

resource "aws_route53_record" "ssm" {
  zone_id = aws_route53_zone.ssm.zone_id
  name    = "ssm.${var.region}.amazonaws.com"
  type    = "A"

  alias {
    name                   = aws_vpc_endpoint.ssm.dns_entry[0].dns_name
    zone_id                = aws_vpc_endpoint.ssm.dns_entry[0].hosted_zone_id
    evaluate_target_health = false
  }
}

# 2. SSM Messages PHZ
resource "aws_route53_zone" "ssm_messages" {
  name = "ssmmessages.${var.region}.amazonaws.com"

  dynamic "vpc" {
    for_each = toset(local.phz_vpc_ids)
    content {
      vpc_id = vpc.value
    }
  }

  tags = {
    Name        = "${var.prefix}-ssmmessages-phz"
    environment = var.environment
  }
}

resource "aws_route53_record" "ssm_messages" {
  zone_id = aws_route53_zone.ssm_messages.zone_id
  name    = "ssmmessages.${var.region}.amazonaws.com"
  type    = "A"

  alias {
    name                   = aws_vpc_endpoint.ssm_messages.dns_entry[0].dns_name
    zone_id                = aws_vpc_endpoint.ssm_messages.dns_entry[0].hosted_zone_id
    evaluate_target_health = false
  }
}

# 3. EC2 Messages PHZ
resource "aws_route53_zone" "ec2_messages" {
  name = "ec2messages.${var.region}.amazonaws.com"

  dynamic "vpc" {
    for_each = toset(local.phz_vpc_ids)
    content {
      vpc_id = vpc.value
    }
  }

  tags = {
    Name        = "${var.prefix}-ec2messages-phz"
    environment = var.environment
  }
}

resource "aws_route53_record" "ec2_messages" {
  zone_id = aws_route53_zone.ec2_messages.zone_id
  name    = "ec2messages.${var.region}.amazonaws.com"
  type    = "A"

  alias {
    name                   = aws_vpc_endpoint.ec2_messages.dns_entry[0].dns_name
    zone_id                = aws_vpc_endpoint.ec2_messages.dns_entry[0].hosted_zone_id
    evaluate_target_health = false
  }
}

# 4. S3 PHZ (Apex + Wildcard for virtual-hosted-style bucket URLs)
resource "aws_route53_zone" "s3" {
  name = "s3.${var.region}.amazonaws.com"

  dynamic "vpc" {
    for_each = toset(local.phz_vpc_ids)
    content {
      vpc_id = vpc.value
    }
  }

  tags = {
    Name        = "${var.prefix}-s3-phz"
    environment = var.environment
  }
}

resource "aws_route53_record" "s3_apex" {
  zone_id = aws_route53_zone.s3.zone_id
  name    = "s3.${var.region}.amazonaws.com"
  type    = "A"

  alias {
    name                   = trimprefix(aws_vpc_endpoint.s3_interface.dns_entry[0].dns_name, "*.")
    zone_id                = aws_vpc_endpoint.s3_interface.dns_entry[0].hosted_zone_id
    evaluate_target_health = false
  }
}

resource "aws_route53_record" "s3_wildcard" {
  zone_id = aws_route53_zone.s3.zone_id
  name    = "*.s3.${var.region}.amazonaws.com"
  type    = "A"

  alias {
    name                   = trimprefix(aws_vpc_endpoint.s3_interface.dns_entry[0].dns_name, "*.")
    zone_id                = aws_vpc_endpoint.s3_interface.dns_entry[0].hosted_zone_id
    evaluate_target_health = false
  }
}
