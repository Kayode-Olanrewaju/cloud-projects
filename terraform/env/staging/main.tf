terraform {
  backend "s3" {
    bucket  = "vlive-tfstate-us-east-1"
    key     = "env/staging/terraform.tfstate"
    region  = "us-east-1"
    encrypt = true
    profile = "staging"
  }
}


provider "aws" {
  region  = "us-east-1"
  profile = "staging"
}


module "vpc" {
  source                = "../../modules/vpc"
  name                  = "vlive"
  env                   = "staging"
  cidr                  = "10.20.0.0/16"
  azs                   = ["us-east-1a", "us-east-1b", "us-east-1c"]
  create_public_subnets = true
  enable_nat_gateway    = true
  single_nat_gateway    = true # flip to false for HA in prod
  # Provide tags expected by the module
  tags = { owner = "platform", env = "staging" }
}


module "eks" {
  source                  = "../../modules/eks"
  name                    = "vlive"
  env                     = "staging"
  cluster_version         = "1.30"
  private_subnet_ids      = module.vpc.private_subnet_ids
  endpoint_private_access = true
  endpoint_public_access  = true
  enable_irsa             = true
  # Only allow trusted static IP for EKS API public access; update if your IP changes
  public_access_cidrs = ["68.184.124.19/32"]
  system_nodegroup    = { min = 2, max = 4, desired = 2 }
  instance_types      = ["m5.large"]
  disk_size           = 50
  capacity_type       = "ON_DEMAND"
  tags                = { owner = "platform", cost_center = "RD" }
}

module "karpenter_iam" {
  source                    = "../../modules/karpenter_iam"
  name                      = "vlive"
  env                       = "staging"
  cluster_name              = module.eks.cluster_name
  oidc_provider_arn         = module.eks.oidc_provider_arn
  service_account_name      = "karpenter"
  service_account_namespace = "karpenter"
  tags                      = { owner = "platform", env = "staging" }
}


