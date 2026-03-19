provider "aws" {
  region  = "us-east-1"
  profile = "staging"
}

module "tf_backend" {
  source   = "../../modules/backend"
  name     = "vlive-tfstate"
  region   = "us-east-1"
  # kms_key_arn = "arn:aws:kms:us-east-1:123456789012:key/xxxx"  # optional
  tags = {
    owner = "platform"
    env   = "shared"
  }
}
