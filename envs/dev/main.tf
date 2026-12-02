module "vpc" {
  source = "../../modules/vpc"

  name                 = "dev"
  cidr_block           = "10.0.0.0/16"
  azs                  = ["eu-west-3a", "eu-west-3b"]
  public_subnet_cidrs  = ["10.0.1.0/24", "10.0.2.0/24"]
  private_subnet_cidrs = ["10.0.11.0/24", "10.0.12.0/24"]
}

output "vpc_id" {
  value = module.vpc.vpc_id
}

output "public_subnet_ids" {
  value = module.vpc.public_subnet_ids
}

output "private_subnet_ids" {
  value = module.vpc.private_subnet_ids
}