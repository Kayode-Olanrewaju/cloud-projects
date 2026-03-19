variable "name" {
  description = "ECR repository name, e.g., vlive/ticket-api"
  type        = string
  validation {
    condition     = length(var.name) > 0
    error_message = "name must be non-empty."
  }
}

variable "image_tag_mutability" {
  description = "MUTABLE or IMMUTABLE tags"
  type        = string
  default     = "IMMUTABLE"
  validation {
    condition     = contains(["MUTABLE", "IMMUTABLE"], var.image_tag_mutability)
    error_message = "image_tag_mutability must be MUTABLE or IMMUTABLE."
  }
}

variable "scan_on_push" {
  description = "Enable basic ECR scan on push (Trivy in CI still recommended)"
  type        = bool
  default     = true
}

variable "kms_key_arn" {
  description = "Optional KMS CMK ARN for SSE-KMS. Leave empty to use AES256."
  type        = string
  default     = ""
}

variable "lifecycle_keep_last" {
  description = "Keep the most recent N tagged images"
  type        = number
  default     = 10
}

variable "expire_untagged_after_days" {
  description = "Expire untagged images older than N days (0 disables that rule)"
  type        = number
  default     = 14
}

variable "force_delete" {
  description = "Allow repo deletion even if images exist (dev only)"
  type        = bool
  default     = false
}

variable "push_principals_arns" {
  description = "List of IAM principal ARNs (users/roles) allowed to PUSH (also implies PULL)"
  type        = list(string)
  default     = []
}

variable "pull_principals_arns" {
  description = "List of IAM principal ARNs allowed to PULL"
  type        = list(string)
  default     = []
}

variable "tags" {
  description = "Common tags"
  type        = map(string)
  default     = {}
}

variable "tag_prefix_list" {
  description = "Tag prefixes to manage for the 'tagged' rule (e.g., [\"v\", \"release-\", \"prod\"]). Leave empty to skip."
  type        = list(string)
  default     = []
}


