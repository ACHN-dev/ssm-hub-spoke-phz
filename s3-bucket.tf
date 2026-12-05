#############################################################
# Demo S3 Bucket & hellocloud.txt Object (ap-southeast-1)
#############################################################

data "aws_caller_identity" "current" {}

resource "aws_s3_bucket" "demo" {
  bucket        = "${var.prefix}-demo-${data.aws_caller_identity.current.account_id}-${var.region}"
  force_destroy = true

  tags = {
    Name        = "${var.prefix}-demo-bucket"
    environment = var.environment
  }
}

resource "aws_s3_bucket_public_access_block" "demo" {
  bucket = aws_s3_bucket.demo.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_object" "hellocloud" {
  bucket  = aws_s3_bucket.demo.id
  key     = "hellocloud.txt"
  content = "Hello from ${var.region} S3 accessed privately via HUB-vpc S3 Interface Endpoint!\n"
}
