# VPC Module (Terraform 1.13.3 + AWS Provider ~> 6.15)

This module provisions a **production-ready AWS Virtual Private Cloud (VPC)** with optional **public and private subnets**, **NAT Gateways**, and **VPC Flow Logs**. It’s designed to be the networking foundation for clusters, apps, and observability systems in enterprise environments.

---

## Overview

A **VPC** is an isolated network environment in AWS where you can launch resources like EC2 instances, EKS clusters, and databases. This module creates a resilient multi-AZ VPC with clear separation between public and private subnets. The inputs act as the **API surface** — you can tune behavior for each environment (e.g., dev, staging, prod) simply by setting different variables.

---

## Features

- Highly-available VPC across multiple Availability Zones (AZs)
- Configurable **public/private subnets** per AZ
- Optional **Internet Gateway (IGW)** and **NAT Gateways** (single or per-AZ)
- Route tables automatically mapped to subnets
- Optional **VPC Flow Logs** to CloudWatch for traffic visibility
- Input validation, lifecycle preconditions, and postconditions for safety
- Consistent tagging across all resources

---

## Version Pinning

```hcl
terraform {
  required_version = ">= 1.13.3"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.15"
    }
  }
}
```

These versions lock Terraform and AWS provider behavior for reproducibility and predictable state evolution.

---

## Inputs (Your Control Surface)

| Variable | Type | Default | Description |
|-----------|------|----------|-------------|
| `name` | `string` | n/a | Base name prefix for all resources. |
| `env` | `string` | n/a | Environment label (e.g., `dev`, `prod`). |
| `cidr` | `string` | n/a | CIDR range for the entire VPC. Must be valid (e.g. `10.0.0.0/16`). |
| `azs` | `list(string)` | n/a | Availability Zones used. Must include ≥2. |
| `public_newbits` | `number` | 8 | Determines subnet size for public subnets. |
| `private_newbits` | `number` | 8 | Determines subnet size for private subnets. |
| `create_public_subnets` | `bool` | `true` | Whether to create public subnets and Internet Gateway. |
| `enable_nat_gateway` | `bool` | `true` | Enables NAT gateways for private subnet outbound internet. |
| `single_nat_gateway` | `bool` | `true` | Use one NAT (cost saver) or one per AZ (HA). |
| `enable_flow_logs` | `bool` | `true` | Enable VPC Flow Logs to CloudWatch. |
| `flow_logs_retention_days` | `number` | `14` | CloudWatch log retention period. |
| `tags` | `map(string)` | `{}` | Additional custom tags merged with standard ones. |

Every input is validated and can be overridden at module call time. Think of these as the **knobs** that define your network topology.

---

## Outputs

| Output | Description |
|---------|-------------|
| `vpc_id` | ID of the created VPC. |
| `vpc_cidr` | CIDR block of the VPC. |
| `public_subnet_ids` | IDs of created public subnets (if any). |
| `private_subnet_ids` | IDs of private subnets. |
| `public_route_table_id` | Route table ID for public subnets. |
| `private_route_table_ids` | List of route table IDs for private subnets. |
| `nat_gateway_ids` | IDs of created NAT gateways (if enabled). |

---

## Architecture Breakdown

### VPC

Creates an isolated virtual network with DNS support enabled. This is the backbone for all network traffic.

### Subnets

- **Public Subnets**: Optional. Used for ingress or bastion hosts, automatically map public IPs.
- **Private Subnets**: Created in every AZ, used for EKS nodes, workloads, or databases.

Both use the `cidrsubnet()` function to deterministically carve address blocks from the main VPC CIDR.

### Internet Gateway (IGW)

Enables outbound internet access for resources in public subnets.

### NAT Gateways

Allow private subnets to reach the internet securely without exposing private IPs.

- `single_nat_gateway = true` → one NAT gateway shared across all AZs.
- `single_nat_gateway = false` → one NAT per AZ for full high availability.

### Route Tables

Automatically created and associated:

- Public route table → IGW route.
- Private route tables → NAT gateway routes.

### Flow Logs

Records metadata for all traffic in/out of the VPC.

- **CloudWatch Log Group** → `/aws/vpc/<name-env>/flow-logs`
- **IAM Role** → Grants Flow Logs service rights to publish log events.
- **Flow Log resource** → Connects the VPC to CloudWatch.

Captured fields include source/destination IPs, ports, protocol, packets, bytes, and ACCEPT/REJECT status. This enables:

- Security forensics and incident analysis
- Debugging connectivity issues (e.g., blocked routes, security groups)
- Compliance evidence for traffic auditing

---

## Precondition and Postcondition Guards

The module includes Terraform lifecycle checks:

- **Preconditions**
  - At least two AZs required for HA.
  - NAT Gateways require public subnets.
- **Postconditions**
  - Number of private subnets must equal AZ count.
  - DNS support and hostnames must stay enabled on the VPC.

These ensure invalid configurations fail fast with human-readable errors.

---

## Example Usage

```hcl
module "vpc" {
  source                = "../../../modules/aws/vpc"
  name                  = "vlive"
  env                   = "dev"
  cidr                  = "10.20.0.0/16"
  azs                   = ["us-east-1a", "us-east-1b", "us-east-1c"]
  create_public_subnets = true
  enable_nat_gateway    = true
  single_nat_gateway    = true
  enable_flow_logs      = true
  flow_logs_retention_days = 14
  tags = {
    owner = "platform"
    cost_center = "R&D"
  }
}
```

For `prod`, you might set:

```hcl
  single_nat_gateway = false  # One per AZ
  flow_logs_retention_days = 30
```

---

## Design Rationale

This module treats input variables as the **public API** — your way to control structure and cost across environments without editing the internals.

- **Dev:** fewer NATs, shorter log retention, cheaper setup.
- **Prod:** multi-AZ NAT, longer log retention, full visibility.
- **Audit:** flow logs only, no NATs.

Every knob has an opinionated default for a secure and operationally sound baseline.

---

## Validation & Safety

- `validation {}` ensures CIDR correctness and AZ count.
- `precondition {}` prevents impossible builds (like NAT without public subnets).
- `postcondition {}` guarantees structure integrity after creation.

These make the module resilient and predictable under automation.

---

## Next Steps

With the VPC tested and deployed, it’s ready to connect downstream modules:

- **EKS Module** – for cluster provisioning in private subnets.
- **ECR Module** – for container registry within same region.
- **Observability Module** – for CloudWatch, Datadog, and VPC Flow Log analysis.

Your networking backbone is now validated and production-grade.
