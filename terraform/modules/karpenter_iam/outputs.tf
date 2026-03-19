output "controller_role_arn" {
  value       = aws_iam_role.karpenter_controller.arn
  description = "IAM role ARN for Karpenter controller (use in ServiceAccount annotation)"
}

output "node_role_arn" {
  value       = aws_iam_role.karpenter_node.arn
  description = "IAM role ARN for Karpenter-provisioned nodes"
}

output "node_instance_profile_name" {
  value       = aws_iam_instance_profile.karpenter_node.name
  description = "Instance profile name Karpenter should attach to nodes"
}
