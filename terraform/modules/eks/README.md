# EKS Module – Design, Decisions, and Deep Dive

This document explains every architectural and design decision behind the **EKS module**. It walks through the logic of each resource, why it exists, and how its configuration supports a production-grade Kubernetes foundation for enterprises like Victory Live.

---

## 1. Purpose and Philosophy

The goal of this EKS module is to create a **secure, scalable, and automatable Kubernetes cluster** on AWS that can serve as the backbone for multiple workloads — from stateful databases to event-driven microservices.

The design focuses on three non-negotiables:

1. **Security:** Least privilege IAM, private API endpoints, and controlled networking.
2. **Resilience:** Managed node groups, rolling updates, and preconditions for version consistency.
3. **Automation:** Terraform-native IRSA (IAM Roles for Service Accounts), tagging standards, and validated inputs.

---

## 2. Terraform and Provider Versions

```hcl
terraform {
  required_version = ">= 1.13.3"
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 6.15" }
    tls = { source = "hashicorp/tls", version = "~> 4.0" }
  }
}
```

### Why pinned versions?

Terraform’s behavior can change subtly between minor releases. By pinning to Terraform 1.13.3 and AWS provider ~> 6.15, we guarantee **deterministic builds** and **consistent lifecycle behavior**, especially for IRSA and `precondition`/`postcondition` blocks that are newer features.

---

## 3. Naming and Tagging

```hcl
locals {
  name        = "${var.name}-${var.env}"
  common_tags = merge(var.tags, { Name = local.name, Environment = var.env, Module = "eks" })
}
```

All resources share consistent tags for governance, cost tracking, and automation pipelines. The `${var.name}-${var.env}` convention ensures unique, predictable identifiers across environments.

---

## 4. IAM Roles

### Cluster Role

The `aws_iam_role.cluster` assumes the EKS service principal and attaches:

- `AmazonEKSClusterPolicy` – enables control plane management.
- `AmazonEKSVpcResourceController` – required for ENI provisioning and IP address management.

### Node Role

The `aws_iam_role.node` is assumed by EC2 instances in node groups. It includes:

- `AmazonEKSWorkerNodePolicy` – base node permissions.
- `AmazonEKS_CNI_Policy` – required for Pod networking via CNI.
- `AmazonEC2ContainerRegistryReadOnly` – allows image pulls from ECR.

**Why explicit roles instead of modules?** Full control. It allows adding custom in-house policies later (like Datadog agents or Karpenter IRSA roles) without breaking upstream modules.

---

## 5. EKS Cluster Definition

```hcl
resource "aws_eks_cluster" "this" {
  name     = local.name
  version  = var.cluster_version
  role_arn = aws_iam_role.cluster.arn

  vpc_config {
    subnet_ids              = var.private_subnet_ids
    endpoint_private_access = var.endpoint_private_access
    endpoint_public_access  = var.endpoint_public_access
  }

  enabled_cluster_log_types = var.cluster_log_types

  lifecycle {
    precondition {
      condition     = length(var.private_subnet_ids) >= 2
      error_message = "EKS needs at least two private subnets."
    }
    postcondition {
      condition     = self.version == var.cluster_version
      error_message = "Cluster version drift detected after apply."
    }
  }
}
```

### Key Design Choices

- **Private-only endpoint by default:** This isolates the control plane from public access, mitigating API exposure.
- **Logging enabled:** Logs (audit, API, scheduler, etc.) go to CloudWatch automatically.
- **Precondition checks:** Protects from bad inputs (like a single subnet).
- **Postcondition drift detection:** Ensures version stays aligned with declared Terraform state.

### Why not use `public + CIDR restrictions`?

Because many enterprise networks use AWS PrivateLink and DirectConnect. Private endpoint access through VPN or Transit Gateway is more controlled and auditable.

---

## 6. OIDC and IRSA

```hcl
resource "aws_iam_openid_connect_provider" "this" {
  count           = var.enable_irsa ? 1 : 0
  url             = aws_eks_cluster.this.identity[0].oidc[0].issuer
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = [data.tls_certificate.oidc[0].certificates[0].sha1_fingerprint]
}
```

### Why IRSA?

IRSA allows Pods to assume IAM roles **without node-level credentials**. This eliminates the need to attach AWS policies to node roles, isolating permissions per workload.

### Why conditional?

For small dev clusters, IRSA adds complexity. Making it toggleable keeps the module flexible.

---

## 7. Node Group Design

```hcl
resource "aws_eks_node_group" "system" {
  cluster_name    = aws_eks_cluster.this.name
  node_group_name = "${local.name}-system"
  node_role_arn   = aws_iam_role.node.arn
  subnet_ids      = var.private_subnet_ids

  scaling_config {
    min_size     = var.system_nodegroup.min
    max_size     = var.system_nodegroup.max
    desired_size = var.system_nodegroup.desired
  }

  ami_type        = var.ami_type
  instance_types  = var.instance_types
  disk_size       = var.disk_size
  capacity_type   = var.capacity_type
  update_config   { max_unavailable = 1 }
}
```

### Reasoning

- **Managed Node Groups:** Managed by AWS, simpler lifecycle management.
- **Scaling Config:** Variable-driven for flexibility per environment (dev = small, prod = large).
- **Rolling Updates:** `max_unavailable = 1` ensures zero downtime node rotation.
- **Precondition on node size:** Prevents out-of-bounds scaling misconfigurations.

### Future Extensions

Later modules (Karpenter, Fargate profiles, or custom autoscalers) will attach here. The current group acts as a stable “system” pool for core add-ons like CoreDNS, Argo CD, and Kyverno.

---

## 8. Networking and Subnetting

The cluster references subnets from the VPC module. The validation requires **at least two private subnets**, ensuring control plane HA. If you connect via VPC endpoints (ECR, S3, CloudWatch), traffic never leaves AWS’s private network.

**Why private-only for EKS?**
In a live-event or ticketing company, public exposure equals high risk. A private-only API endpoint ensures deployments and CI/CD systems authenticate through VPN or DirectConnect tunnels.

---

## 9. Outputs and Their Purpose

| Output | Description |
|--------|--------------|
| `cluster_name` | For kubeconfig setup, Argo CD config, and CI/CD references. |
| `cluster_endpoint` | Used by automation pipelines and monitoring agents. |
| `cluster_ca` | For constructing kubeconfig certificates. |
| `oidc_provider_arn` | Enables IRSA integrations for tools like Karpenter or ExternalDNS. |
| `node_role_arn` | Referenced by autoscalers or add-ons that need node-level privileges. |

Each output is consumed downstream by the GitOps layer, ensuring the platform remains declarative end-to-end.

---

## 10. Environment Behavior

| Environment | Access | Scaling | Logs | Notes |
|--------------|---------|----------|------|-------|
| **Dev** | Public+Private | Small (2–4) | Enabled | Fast iteration; lower cost. |
| **Staging** | Private | Medium (3–5) | Enabled | Mirrors production behavior. |
| **Production** | Private only | Large (5–10) | Mandatory | Tight IAM, IRSA enforced. |

The module’s input variables (like `capacity_type`, `endpoint_public_access`, and `system_nodegroup`) make this behavior configurable per environment.

---

## 11. Security Posture

- IRSA removes need for node-level AWS credentials.
- API access locked down (private endpoint by default).
- Control plane logging enabled for audit visibility.
- IAM policies scoped to minimal AWS-managed roles.
- Tags and environment metadata improve audit traceability.

These principles collectively achieve **SOC 2 alignment** and are compatible with **CIS EKS Benchmark** recommendations.

---

## 12. Integration Roadmap

This module lays the groundwork for the following integrations:

- **Argo CD (GitOps):** Consumes `cluster_endpoint` and `cluster_ca`.
- **Kyverno:** Uses IRSA and OIDC for policy webhooks.
- **Trivy Operator:** Deployed into the cluster post-provision.
- **Karpenter:** Uses the node IAM role as a bootstrap trust root.
- **Datadog:** Hooks into control-plane logs and node metrics via IRSA.

---

## 13. This Design Works for

event-driven,latency-sensitive, and cost-sensitive. The EKS setup aligns perfectly:

- **Multi-AZ private subnets:** Reduce downtime for event bursts.
- **IRSA:** Allows fine-grained access (e.g., only Karpenter can manage EC2 APIs).
- **Scalable node groups:** Handle sudden ticket sale spikes automatically.
- **Logging and audit trails:** Satisfy compliance and partner visibility requirements.

This is how you build a Kubernetes platform that doesn’t just run containers — it runs a business.

---

## 14. Next Steps

1. Apply this module (`terraform apply`).
2. Configure kubeconfig:  

   ```bash
   aws eks update-kubeconfig --name vlive-dev --region us-east-1
   ```

3. Validate:

   ```bash
   kubectl get nodes
   kubectl get pods -A
   ```

4. Once verified, we’ll layer:
   - Argo CD & Kyverno (GitOps + Policy)
   - Karpenter (Auto-scaling)
   - Datadog (Observability)

This sequence turns infrastructure into a living, self-healing, and compliant platform
