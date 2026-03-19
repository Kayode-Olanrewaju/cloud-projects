output "cluster_name" {
  description = "EKS cluster name created by the eks module"
  value       = module.eks.cluster_name
}

output "oidc_provider_arn" {
  description = "ARN of the OIDC provider created for the EKS cluster"
  value       = module.eks.oidc_provider_arn
}

