output "cluster_name" {
  value       = aws_eks_cluster.this.name
  description = "EKS cluster name"
}

output "cluster_arn" {
  value       = aws_eks_cluster.this.arn
  description = "EKS cluster ARN"
}

output "cluster_endpoint" {
  value       = aws_eks_cluster.this.endpoint
  description = "API server endpoint"
}

output "cluster_ca" {
  value       = aws_eks_cluster.this.certificate_authority[0].data
  description = "Base64 cluster CA data"
  sensitive   = true
}

output "cluster_version" {
  value       = aws_eks_cluster.this.version
  description = "Actual cluster version"
}

output "oidc_provider_arn" {
  value       = try(aws_iam_openid_connect_provider.this[0].arn, null)
  description = "IRSA OIDC provider ARN (null if IRSA disabled)"
}

output "node_role_arn" {
  value       = aws_iam_role.node.arn
  description = "Nodegroup IAM role ARN"
}
