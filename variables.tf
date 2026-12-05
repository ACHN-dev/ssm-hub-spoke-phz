variable "region" {
  description = "AWS region for the Hub-and-Spoke lab."
  type        = string
  default     = "ap-southeast-1"
}

variable "prefix" {
  description = "Naming prefix for all resources."
  type        = string
  default     = "ssm-hub-spoke"
}

variable "environment" {
  description = "Environment tag."
  type        = string
  default     = "dev"
}

variable "hub_vpc_cidr" {
  description = "CIDR block for the centralized HUB VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "hub_private_subnet_cidr" {
  description = "Private subnet CIDR inside HUB VPC for VPC Interface Endpoints."
  type        = string
  default     = "10.0.1.0/24"
}

variable "spokes" {
  description = "Spoke VPC definitions with non-overlapping CIDRs and static private IPs."
  type = map(object({
    vpc_cidr     = string
    subnet_cidr  = string
    instance_ip  = string
    display_name = string
  }))
  default = {
    spoke1 = {
      vpc_cidr     = "10.10.0.0/16"
      subnet_cidr  = "10.10.1.0/24"
      instance_ip  = "10.10.1.201"
      display_name = "private-instance01"
    }
    spoke2 = {
      vpc_cidr     = "172.16.0.0/16"
      subnet_cidr  = "172.16.1.0/24"
      instance_ip  = "172.16.1.201"
      display_name = "private-instance02"
    }
    spoke3 = {
      vpc_cidr     = "192.168.0.0/16"
      subnet_cidr  = "192.168.1.0/24"
      instance_ip  = "192.168.1.201"
      display_name = "private-instance03"
    }
  }
}

variable "instance_type" {
  description = "EC2 instance type for spoke instances."
  type        = string
  default     = "t3.micro"
}
