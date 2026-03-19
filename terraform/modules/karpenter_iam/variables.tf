variable "name" {
  description = "Base name, e.g., vlive"
  type        = string
}

variable "env" {
  description = "Environment, e.g., dev/prod"
  type        = string
}

variable "cluster_name" {
  description = "EKS cluster name (used for tagging docs/reference)"
  type        = string
}

variable "oidc_provider_arn" {
  description = "IAM OIDC provider ARN from EKS module (for IRSA trust)"
  type        = string
}

variable "service_account_name" {
  description = "Karpenter Controller ServiceAccount name"
  type        = string
  default     = "karpenter"
}

variable "service_account_namespace" {
  description = "Namespace where Karpenter is installed"
  type        = string
  default     = "karpenter"
}

variable "tags" {
  description = "Common tags"
  type        = map(string)
  default     = {}
}
