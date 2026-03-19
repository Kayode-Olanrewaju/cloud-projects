variable "name" {
  description = "Base name, e.g., vlive-tfstate"
  type        = string
}

variable "region" {
  description = "Region for bucket & table"
  type        = string
}

variable "force_destroy" {
  description = "Allow bucket destroy even if objects exist (dev only)"
  type        = bool
  default     = false
}

variable "kms_key_arn" {
  description = "Optional KMS key for SSE-KMS (else AES256)"
  type        = string
  default     = ""
}

variable "lifecycle_days_noncurrent" {
  description = "Noncurrent version transition to IA/Glacier (days)"
  type        = number
  default     = 30
}

variable "tags" {
  type        = map(string)
  default     = {}
}
