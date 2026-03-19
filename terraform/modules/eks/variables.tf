variable "name" {
  description = "Base name (e.g., vlive)"
  type        = string
}

variable "env" {
  description = "Environment (e.g., dev, prod)"
  type        = string
}

variable "cluster_version" {
  description = "Kubernetes version (e.g., 1.30)"
  type        = string
  validation {
    condition     = can(regex("^1\\.(2[0-9]|[3-9][0-9])$", var.cluster_version)) || can(regex("^1\\.[0-9]{2}$", var.cluster_version))
    error_message = "Provide a valid major.minor version like 1.29, 1.30."
  }
}

variable "private_subnet_ids" {
  description = "Private subnet IDs for control plane & nodes (>=2)"
  type        = list(string)
  validation {
    condition     = length(var.private_subnet_ids) >= 2
    error_message = "At least two private subnets are required."
  }
}

variable "endpoint_private_access" {
  description = "Enable private API endpoint"
  type        = bool
  default     = true
}

variable "endpoint_public_access" {
  description = "Enable public API endpoint"
  type        = bool
  default     = false
}

variable "cluster_log_types" {
  description = "EKS control plane log types to enable"
  type        = list(string)
  default     = ["api","audit","authenticator","controllerManager","scheduler"]
}

variable "enable_irsa" {
  description = "Create IAM OIDC provider for IRSA"
  type        = bool
  default     = true
}

variable "system_nodegroup" {
  description = "System node group size"
  type = object({
    min     : number
    max     : number
    desired : number
  })
  default = { min = 2, max = 4, desired = 2 }
  validation {
    condition     = var.system_nodegroup.min >= 1 && var.system_nodegroup.max >= var.system_nodegroup.min && var.system_nodegroup.desired >= var.system_nodegroup.min
    error_message = "Nodegroup sizes must be sane: max>=min and desired>=min."
  }
}

variable "instance_types" {
  description = "Instance types for the system node group"
  type        = list(string)
  default     = ["m5.large"]
}

variable "disk_size" {
  description = "Node root volume size (GiB)"
  type        = number
  default     = 50
}

variable "ami_type" {
  description = "AMI type (e.g., AL2_x86_64, AL2_x86_64_GPU, BOTTLEROCKET_x86_64)"
  type        = string
  default     = "AL2_x86_64"
}

variable "capacity_type" {
  description = "ON_DEMAND or SPOT"
  type        = string
  default     = "ON_DEMAND"
  validation {
    condition     = contains(["ON_DEMAND","SPOT"], var.capacity_type)
    error_message = "capacity_type must be ON_DEMAND or SPOT."
  }
}

variable "tags" {
  description = "Common tags"
  type        = map(string)
  default     = {}
}
variable "public_access_cidrs" {
  description = "Allowed CIDRs for public API endpoint (used only if endpoint_public_access = true)"
  type        = list(string)
  default     = []
}
