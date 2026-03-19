provider "aws" {
  region  = "us-east-1"
  profile = "staging"
}

module "ecr_core" {
  source                     = "../../modules/ecr"
  name                       = "vlive/ticket-api"
  tags                       = { env = "staging", owner = "platform" }
  tag_prefix_list            = ["v", "prod"]
  lifecycle_keep_last        = 10
  expire_untagged_after_days = 14
  # push_principals_arns = [...]
  # pull_principals_arns = [...]
}