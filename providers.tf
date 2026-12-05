# Default provider: Singapore (HUB-vpc + Spoke-vpc1)
provider "aws" {
  region = var.hub_region
}

# Spoke-vpc2: Tokyo (Japan)
provider "aws" {
  alias  = "tokyo"
  region = var.tokyo_region
}

# Spoke-vpc3: Ireland
provider "aws" {
  alias  = "ireland"
  region = var.ireland_region
}
