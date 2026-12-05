#############################################################
# Outputs for Hub-and-Spoke Centralized Endpoints Lab
#############################################################

output "hub_vpc_id" {
  description = "ID of the centralized HUB VPC"
  value       = aws_vpc.hub.id
}

output "spoke_vpc_ids" {
  description = "IDs of the Spoke VPCs"
  value       = { for k, v in aws_vpc.spoke : k => v.id }
}

output "vpc_endpoints" {
  description = "Centralized Interface VPC Endpoints in HUB VPC"
  value = {
    ssm          = aws_vpc_endpoint.ssm.id
    ssm_messages = aws_vpc_endpoint.ssm_messages.id
    ec2_messages = aws_vpc_endpoint.ec2_messages.id
    s3_interface = aws_vpc_endpoint.s3_interface.id
  }
}

output "demo_s3_bucket" {
  description = "Demo S3 bucket containing hellocloud.txt"
  value       = aws_s3_bucket.demo.bucket
}

output "spoke_instances" {
  description = "Spoke EC2 instance IDs and private IPs"
  value = {
    for k, v in aws_instance.spoke : k => {
      id         = v.id
      private_ip = v.private_ip
    }
  }
}

output "session_manager_commands" {
  description = "AWS CLI commands to connect to each Spoke private instance via HUB endpoints"
  value = {
    for k, v in aws_instance.spoke :
    k => "aws ssm start-session --target ${v.id} --region ${var.region}"
  }
}

output "s3_test_command" {
  description = "Command to run inside any Spoke instance to verify S3 Interface Endpoint access"
  value       = "aws s3 cp s3://${aws_s3_bucket.demo.bucket}/hellocloud.txt - --region ${var.region}"
}
