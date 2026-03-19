# ECR Module (Terraform 1.13.3 + AWS Provider ~> 6.15)

This module provisions a **secure, lifecycle-managed AWS Elastic Container Registry (ECR)** for container image storage and distribution. It’s built for enterprise use—supporting encryption, image scanning, and cross-account sharing while adapting gracefully to development, staging, and production environments.

---

## Overview

The **Elastic Container Registry (ECR)** is AWS’s managed Docker-compatible registry. This module abstracts its setup into a single Terraform unit that:

- Creates a private ECR repository with encryption and immutability controls.
- Enables image scanning on push for basic vulnerability detection.
- Applies a configurable **lifecycle policy** to prune old or untagged images.
- Optionally attaches a **cross-account IAM policy** for push/pull access.

Each input variable acts as an API switch that modifies behavior depending on the environment you’re targeting. For instance, development may favor quick iteration and permissive deletion, while production demands immutability and retention.

---

## Key Features

- **Encryption at rest** using AES-256 or your own KMS key.
- **Scan on push** to automatically flag vulnerable image layers.
- **Image tag immutability** for controlled versioning.
- **Lifecycle rules** to remove stale or untagged images.
- **Cross-account access** via custom repository policies.
- **Fine-grained validation and lifecycle guards** for secure, predictable behavior.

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

These constraints ensure compatibility with the modern AWS API and Terraform's 1.13.x improvements in provider dependency and lifecycle management.

---

## Inputs (Behavior Controls)

| Variable | Type | Default | Purpose |
|-----------|------|----------|----------|
| `name` | string | n/a | Repository name (e.g., `vlive/api-service`). |
| `image_tag_mutability` | string | `IMMUTABLE` | Whether tags can be overwritten (`MUTABLE` for dev). |
| `scan_on_push` | bool | `true` | Enables AWS-managed CVE scanning on image push. |
| `kms_key_arn` | string | `""` | Custom CMK ARN for encryption (fallback to AES256). |
| `lifecycle_keep_last` | number | `10` | Keep this many latest tagged images. |
| `expire_untagged_after_days` | number | `14` | Expire untagged images older than this many days. |
| `force_delete` | bool | `false` | Allow repo deletion even if images exist (dev only). |
| `push_principals_arns` | list(string) | `[]` | IAM ARNs permitted to push (cross-account). |
| `pull_principals_arns` | list(string) | `[]` | IAM ARNs permitted to pull. |
| `tags` | map(string) | `{}` | Common tags merged into all resources. |

Each variable is a deliberate control lever—your environment-level API for enforcing standards or relaxing constraints.

---

## Outputs

| Output | Description |
|---------|-------------|
| `repository_name` | ECR repository name. |
| `repository_arn` | Repository ARN for IAM or audit references. |
| `repository_url` | Docker URL for pushing/pulling images. |
| `repository_policy_json` | The final applied repository policy. |

---

## Architecture Behavior by Environment

### **Development (Speed > Purity)**

- `image_tag_mutability = "MUTABLE"` → rebuild and overwrite images freely.
- `force_delete = true` → tear down easily, skip manual cleanup.
- `lifecycle_keep_last = 5` and `expire_untagged_after_days = 3` → save space.
- Encryption defaults to AES-256 (simple, no CMK overhead).

Outcome: rapid iteration, low cost, and minimal operational friction.

### **Staging (Validation Zone)**

- `image_tag_mutability = "IMMUTABLE"` → version control discipline.
- `scan_on_push = true` → security baseline.
- `force_delete = false` → prevent accidental deletions.
- `lifecycle_keep_last = 10`, `expire_untagged_after_days = 7`.
- Optional CMK encryption (`kms_key_arn`) for compliance testing.

Outcome: near-prod fidelity, policy enforcement, and traceability.

### **Production (Stability > Convenience)**

- `image_tag_mutability = "IMMUTABLE"` always.
- `scan_on_push = true` + external **Trivy controller** integration.
- `kms_key_arn` = enterprise-managed CMK for full audit trail.
- `lifecycle_keep_last = 25`, `expire_untagged_after_days = 0` (no expiry).
- Cross-account access locked to controlled CI/CD roles only.

Outcome: auditable, compliant, and tamper-resistant image supply chain.

---

## How Lifecycle Management Works

ECR’s **lifecycle policies** control repository hygiene. The module builds two rules:

1. **Keep only the latest N tagged images** (`lifecycle_keep_last`).
2. **Expire untagged images after X days** (`expire_untagged_after_days`).

Together, they prevent bloated registries and unbounded storage growth, especially in dev and staging environments where frequent builds occur.

In production, you can disable untagged expiry (`0`) to retain audit history for rollbacks or investigations.

---

## Cross-Account Access Explained

This module supports granting **cross-account push/pull permissions** without exposing credentials. You provide the **IAM ARNs** of trusted principals:

```hcl
push_principals_arns = ["arn:aws:iam::111111111111:role/CICD"]
pull_principals_arns = ["arn:aws:iam::222222222222:role/Runtime"]
```

The module constructs a repository policy that:

- Grants **push roles** both push and pull actions.
- Grants **pull roles** read-only (batch get, list, describe) permissions.

> Note: Each external principal must still call `ecr:GetAuthorizationToken` in their own account. This policy only governs access to the repo itself.

This separation of responsibilities supports **federated build systems** (e.g., one central registry shared by multiple business units).

---

## Security Considerations

- **Encryption:** Defaults to AES-256 but can elevate to CMK with `kms_key_arn`.
- **Scan on Push:** Light-weight AWS vulnerability scan; use **Trivy** or **Grype** for deeper analysis.
- **Immutability:** Prevents tag overwrite, mitigating supply chain tampering.
- **Cross-account sharing:** Explicit by ARNs only—no wildcards.
- **Force delete:** Off in all production contexts to prevent accidental loss.

---

## Example Usage

### Basic (Dev)

```hcl
module "ecr_dev" {
  source = "../../../modules/aws/ecr"
  name   = "vlive/dev-api"
  image_tag_mutability = "MUTABLE"
  force_delete = true
  lifecycle_keep_last = 5
  expire_untagged_after_days = 3
  tags = { env = "dev" }
}
```

### Production (with cross-account CI/CD)

```hcl
module "ecr_prod" {
  source  = "../../../modules/aws/ecr"
  name    = "vlive/prod-api"
  scan_on_push = true
  image_tag_mutability = "IMMUTABLE"
  kms_key_arn = "arn:aws:kms:us-east-1:123456789012:key/xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
  push_principals_arns = ["arn:aws:iam::111111111111:role/GitHubActions"]
  pull_principals_arns = ["arn:aws:iam::222222222222:role/ProdEKSNodes"]
  tags = { env = "prod", owner = "platform" }
}
```

---

## Why This Matters in Enterprise

ECR is the **first gate** of the container supply chain. A disciplined setup ensures:

- Vulnerable or overwritten images don’t reach production.
- Cost remains predictable across environments.
- Security and compliance rules propagate automatically.
- Multi-account organizations (like Victory Live) can centralize trusted registries without bottlenecks.

This module codifies those standards while giving developers freedom where appropriate.

---

## Next Steps

With ECR in place, your pipeline can:

1. Push validated builds into this registry (via GitHub Actions or Jenkins).
2. Reference `repository_url` directly from **Argo CD** or **Helm** deployments.
3. Combine with **Trivy** scans or **Kyverno** policies for runtime guardrails.

Next module up: **EKS** — where these images come to life under GitOps and Karpenter autoscaling.
