#############################################################
# Outputs for Multi-Region Hub-and-Spoke Lab
#############################################################

output "hub_vpc_id" {
  description = "Singapore HUB VPC ID"
  value       = aws_vpc.hub.id
}

output "spoke_vpc_ids" {
  description = "Spoke VPC IDs across Singapore, Tokyo, and Ireland"
  value = {
    spoke1_singapore = aws_vpc.spoke1.id
    spoke2_tokyo     = aws_vpc.spoke2.id
    spoke3_ireland   = aws_vpc.spoke3.id
  }
}

output "hub_vpc_endpoints" {
  description = "Centralized Interface Endpoints in Singapore HUB VPC"
  value = {
    ssm          = aws_vpc_endpoint.hub_ssm.id
    ssm_messages = aws_vpc_endpoint.hub_ssm_messages.id
    ec2_messages = aws_vpc_endpoint.hub_ec2_messages.id
    s3_interface = aws_vpc_endpoint.hub_s3_interface.id
  }
}

output "demo_s3_bucket" {
  description = "Demo S3 bucket in ap-southeast-1 containing hellocloud.txt"
  value       = aws_s3_bucket.demo.bucket
}

output "session_manager_commands" {
  description = "AWS CLI commands to connect to each regional Spoke private instance"
  value = {
    spoke1_singapore = "aws ssm start-session --target ${aws_instance.spoke1.id} --region ${var.hub_region}"
    spoke2_tokyo     = "aws ssm start-session --target ${aws_instance.spoke2.id} --region ${var.tokyo_region}"
    spoke3_ireland   = "aws ssm start-session --target ${aws_instance.spoke3.id} --region ${var.ireland_region}"
  }
}

output "s3_download_command" {
  description = "Run inside ANY Spoke (Singapore, Tokyo, or Ireland) to download hellocloud.txt privately via Singapore HUB S3 Interface Endpoint"
  value       = "aws s3 cp s3://${aws_s3_bucket.demo.bucket}/hellocloud.txt /tmp/hellocloud.txt --region ${var.hub_region} && cat /tmp/hellocloud.txt"
}
