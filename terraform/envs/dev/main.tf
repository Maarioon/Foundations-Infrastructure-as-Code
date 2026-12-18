provider "aws" {
  region = var.region
  default_tags {
    tags = { Project = "vpc-foundation", Environment = "dev", ManagedBy = "terraform" }
  }
}

module "vpc" {
  source             = "../../modules/vpc"
  name               = "vpcf-dev"
  cidr               = var.vpc_cidr
  single_nat_gateway = true
}

module "container_host" {
  source                = "../../modules/container_host"
  name                  = "vpcf-dev"
  vpc_id                = module.vpc.vpc_id
  subnet_id             = module.vpc.private_subnet_ids[0]
  image                 = var.app_image
  allowed_ingress_cidrs = [var.vpc_cidr]
}
