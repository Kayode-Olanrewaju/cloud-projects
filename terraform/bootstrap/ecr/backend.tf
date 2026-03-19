terraform {
  backend "s3" {
    bucket       = "vlive-tfstate-us-east-1"
    key          = "bootstrap/ecr/terraform.tfstate"
    region       = "us-east-1"
    use_lockfile = true
    encrypt      = true
    profile      = "staging"
  }
}
