variable "name" {
  description = "Base name for resources (e.g., vlive)"
  type        = string
}

variable "env" {
  description = "Environment tag (e.g., dev, prod)"
  type        = string
}

variable "cidr" {
  description = "VPC CIDR block"
  type        = string
  validation {
    condition     = can(cidrnetmask(var.cidr))
    error_message = "cidr must be a valid CIDR, e.g., 10.0.0.0/16."
  }
}

variable "azs" {
  description = "List of AZs to use (min 2)"
  type        = list(string)
  validation {
    condition     = length(var.azs) >= 2
    error_message = "Provide at least two AZs for HA."
  }
}

variable "public_newbits" {
  description = "Subnet newbits for public subnets (e.g., 8 gives /24 if VPC is /16)"
  type        = number
  default     = 8
}

variable "private_newbits" {
  description = "Subnet newbits for private subnets"
  type        = number
  default     = 8
}

variable "create_public_subnets" {
  description = "Create public subnets + IGW"
  type        = bool
  default     = true
}

variable "enable_nat_gateway" {
  description = "Create NAT gateway(s) for private egress"
  type        = bool
  default     = true
}

variable "single_nat_gateway" {
  description = "Use one NAT gateway in the first AZ (cost-saver) vs per-AZ"
  type        = bool
  default     = true
}

variable "enable_flow_logs" {
  description = "Enable VPC Flow Logs to CloudWatch"
  type        = bool
  default     = true
}

variable "flow_logs_retention_days" {
  description = "CloudWatch log retention (days)"
  type        = number
  default     = 14
}

variable "tags" {
  description = "Common tags"
  type        = map(string)
  default     = {}
}
