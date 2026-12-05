#############################################################
# 1. EC2 IAM Role & Instance Profile (Spoke 1 — Singapore)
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
# 2. SSM Hybrid Role & Activation (Spoke 2 Tokyo + Spoke 3 Ireland)
# Registers remote EC2 instances as mi-... nodes in Singapore
# so ALL 3 regions share the single Singapore HUB VPC endpoints.
#############################################################

resource "aws_iam_role" "ssm_hybrid_role" {
  name = "${var.prefix}-ssm-hybrid-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ssm.amazonaws.com"
        }
      }
    ]
  })

  tags = {
    Name        = "${var.prefix}-ssm-hybrid-role"
    environment = var.environment
  }
}

resource "aws_iam_role_policy_attachment" "ssm_hybrid_core" {
  role       = aws_iam_role.ssm_hybrid_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy" "ssm_hybrid_s3_read" {
  name = "${var.prefix}-ssm-hybrid-s3-read"
  role = aws_iam_role.ssm_hybrid_role.id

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

resource "aws_ssm_activation" "remote_spokes" {
  name               = "${var.prefix}-remote-spokes-activation"
  description        = "Registers Tokyo and Ireland spokes as hybrid nodes in ${var.hub_region}"
  iam_role           = aws_iam_role.ssm_hybrid_role.name
  registration_limit = 2

  depends_on = [
    aws_iam_role_policy_attachment.ssm_hybrid_core,
    aws_iam_role_policy.ssm_hybrid_s3_read
  ]
}
