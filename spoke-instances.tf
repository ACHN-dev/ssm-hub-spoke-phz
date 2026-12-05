#############################################################
# IAM Role for Spoke EC2 Instances (SSM + Demo S3 Read)
#############################################################

resource "aws_iam_role" "spoke_ssm_role" {
  name = "${var.prefix}-spoke-ssm-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })

  tags = {
    Name        = "${var.prefix}-spoke-ssm-role"
    environment = var.environment
  }
}

resource "aws_iam_role_policy_attachment" "spoke_ssm_core" {
  role       = aws_iam_role.spoke_ssm_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy" "spoke_s3_read" {
  name = "${var.prefix}-spoke-s3-read"
  role = aws_iam_role.spoke_ssm_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:ListBucket"
        ]
        Resource = [
          aws_s3_bucket.demo.arn,
          "${aws_s3_bucket.demo.arn}/*"
        ]
      }
    ]
  })
}

resource "aws_iam_instance_profile" "spoke_ssm_profile" {
  name = "${var.prefix}-spoke-ssm-profile"
  role = aws_iam_role.spoke_ssm_role.name

  tags = {
    Name        = "${var.prefix}-spoke-ssm-profile"
    environment = var.environment
  }
}

#############################################################
# Spoke Security Groups (No Inbound, Outbound 443 -> HUB VPC)
#############################################################

resource "aws_security_group" "spoke_ec2_sg" {
  for_each = var.spokes

  name        = "${var.prefix}-${each.key}-ec2-sg"
  description = "No inbound. Outbound HTTPS (443) to HUB VPC endpoints only."
  vpc_id      = aws_vpc.spoke[each.key].id

  tags = {
    Name        = "${var.prefix}-${each.key}-ec2-sg"
    environment = var.environment
  }
}

resource "aws_vpc_security_group_egress_rule" "spoke_to_hub_https" {
  for_each = var.spokes

  security_group_id = aws_security_group.spoke_ec2_sg[each.key].id
  cidr_ipv4         = var.hub_vpc_cidr
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "HTTPS outbound to HUB VPC Interface Endpoints (SSM + S3)"
}

#############################################################
# Spoke Private EC2 Instances (Ubuntu 24.04)
#############################################################

data "aws_ami" "ubuntu_2404" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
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

resource "aws_instance" "spoke" {
  for_each = var.spokes

  ami                         = data.aws_ami.ubuntu_2404.id
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.spoke_private[each.key].id
  private_ip                  = each.value.instance_ip
  iam_instance_profile        = aws_iam_instance_profile.spoke_ssm_profile.name
  vpc_security_group_ids      = [aws_security_group.spoke_ec2_sg[each.key].id]
  associate_public_ip_address = false

  tags = {
    Name        = each.value.display_name
    Spoke       = each.key
    environment = var.environment
  }

  depends_on = [
    aws_route.hub_to_spoke,
    aws_route.spoke_to_hub,
    aws_vpc_endpoint.ssm,
    aws_vpc_endpoint.ssm_messages,
    aws_vpc_endpoint.ec2_messages,
    aws_vpc_endpoint.s3_interface,
    aws_route53_record.ssm,
    aws_route53_record.ssm_messages,
    aws_route53_record.ec2_messages,
    aws_route53_record.s3_apex,
    aws_route53_record.s3_wildcard
  ]
}
