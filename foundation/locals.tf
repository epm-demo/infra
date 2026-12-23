data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

locals {
  name       = "epm-demo"
  region     = data.aws_region.current.region
  account_id = data.aws_caller_identity.current.account_id
  vpc_cidr   = "10.40.0.0/16"

  zones = {
    a = { availability_zone = "eu-north-1a", public_cidr = "10.40.0.0/24", private_cidr = "10.40.10.0/24" }
    b = { availability_zone = "eu-north-1b", public_cidr = "10.40.1.0/24", private_cidr = "10.40.11.0/24" }
  }

  public_subnet_ids  = [for zone in keys(local.zones) : aws_subnet.public[zone].id]
  private_subnet_ids = [for zone in keys(local.zones) : aws_subnet.private[zone].id]
}
