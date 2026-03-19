# versions.tf - Specifies required Terraform and provider versions for EKS module


terraform {
  required_version = ">= 1.13.3"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.15" }
    tls = { source = "hashicorp/tls", version = "~> 4.0" }
  }
}
