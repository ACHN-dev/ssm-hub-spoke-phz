variable "prefix" {
  description = "Naming prefix for all resources."
  type        = string
  default     = "ssm-mr-hub"
}

variable "environment" {
  description = "Environment tag."
  type        = string
  default     = "dev"
}

variable "hub_region" {
  description = "Primary region for HUB-vpc, S3 bucket, and Spoke-vpc1 (Singapore)."
  type        = string
  default     = "ap-southeast-1"
}

variable "tokyo_region" {
  description = "Region for Spoke-vpc2 (Japan)."
  type        = string
  default     = "ap-northeast-1"
}

variable "ireland_region" {
  description = "Region for Spoke-vpc3 (Ireland)."
  type        = string
  default     = "eu-west-1"
}

variable "hub_vpc_cidr" {
  description = "CIDR block for HUB-vpc (Singapore)."
  type        = string
  default     = "10.0.0.0/16"
}

variable "hub_subnet_cidr" {
  description = "Private subnet CIDR in HUB-vpc."
  type        = string
  default     = "10.0.1.0/24"
}

variable "spoke1_vpc_cidr" {
  description = "CIDR block for Spoke-vpc1 (Singapore)."
  type        = string
  default     = "10.10.0.0/16"
}

variable "spoke1_subnet_cidr" {
  description = "Private subnet CIDR in Spoke-vpc1."
  type        = string
  default     = "10.10.1.0/24"
}

variable "spoke2_vpc_cidr" {
  description = "CIDR block for Spoke-vpc2 (Japan)."
  type        = string
  default     = "172.16.0.0/16"
}

variable "spoke2_subnet_cidr" {
  description = "Private subnet CIDR in Spoke-vpc2."
  type        = string
  default     = "172.16.1.0/24"
}

variable "spoke3_vpc_cidr" {
  description = "CIDR block for Spoke-vpc3 (Ireland)."
  type        = string
  default     = "192.168.0.0/16"
}

variable "spoke3_subnet_cidr" {
  description = "Private subnet CIDR in Spoke-vpc3."
  type        = string
  default     = "192.168.1.0/24"
}

variable "instance_type" {
  description = "EC2 instance type across all spokes."
  type        = string
  default     = "t3.micro"
}
