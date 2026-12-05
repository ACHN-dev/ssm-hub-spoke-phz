#############################################################
# Outputs for Multi-Region 1-HUB Centralized Endpoints Lab
#############################################################

output "hub_vpc_id" {
  description = "Singapore HUB VPC ID (the ONLY VPC with Interface Endpoints)"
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
  description = "Centralized Interface Endpoints in Singapore HUB VPC (4 ENIs total)"
  value = {
    ssm          = aws_vpc_endpoint.hub_ssm.id
    ssm_messages = aws_vpc_endpoint.hub_ssm_messages.id
    ec2_messages = aws_vpc_endpoint.hub_ec2_messages.id
    s3_interface = aws_vpc_endpoint.hub_s3_interface.id
  }
}

output "ssm_hybrid_activation_id" {
  description = "SSM Hybrid Activation ID in Singapore used by Tokyo and Ireland spokes"
  value       = aws_ssm_activation.remote_spokes.id
}

output "demo_s3_bucket" {
  description = "Demo S3 bucket in ap-southeast-1 containing hellocloud.txt"
  value       = aws_s3_bucket.demo.bucket
}

output "check_ssm_nodes" {
  description = "List all 3 managed nodes in Singapore (1x i-... for SG + 2x mi-... for Tokyo & Ireland)"
  value       = "aws ssm describe-instance-information --region ${var.hub_region} --query 'InstanceInformationList[].[InstanceId,IPAddress,PingStatus,ResourceType]' --output table"
}

output "spoke1_connect_command" {
  description = "Connect to Spoke 1 (Singapore) via Session Manager"
  value       = "aws ssm start-session --target ${aws_instance.spoke1.id} --region ${var.hub_region}"
}

output "s3_download_command_spoke1" {
  description = "Run inside Spoke 1 (Singapore) using EC2 instance profile"
  value       = "aws s3 cp s3://${aws_s3_bucket.demo.bucket}/hellocloud.txt /tmp/hellocloud.txt --region ${var.hub_region} && cat /tmp/hellocloud.txt"
}

output "s3_presign_command" {
  description = "Generate a temporary presigned URL on your laptop to test private S3 download via curl from Tokyo/Ireland hybrid nodes"
  value       = "aws s3 presign s3://${aws_s3_bucket.demo.bucket}/hellocloud.txt --region ${var.hub_region} --expires-in 900"
}
