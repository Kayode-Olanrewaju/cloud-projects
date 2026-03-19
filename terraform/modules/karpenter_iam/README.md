# Karpenter and Its Terraform Module

This document explains what **Karpenter** is, why it matters in a production Kubernetes setup, and what our **Terraform Karpenter IAM module** does within the Victory Live infrastructure project.

---

## 1. What is Karpenter?

Karpenter is an **open-source node lifecycle controller** built by AWS. It automates the process of scaling Kubernetes clusters by dynamically launching and terminating EC2 instances based on the real-time needs of your workloads.

Unlike the legacy Kubernetes Cluster Autoscaler, Karpenter doesn’t rely on static node groups. It directly provisions the most appropriate instances (type, size, and availability zone) to fit pending pods.

### In Simple Terms

Karpenter watches for unschedulable pods — pods that the current nodes can’t host because of CPU, memory, or constraints — and immediately launches new EC2 instances with the right capacity to fit those pods. When demand drops, Karpenter drains and terminates idle nodes automatically.

This makes clusters:

- **Faster to scale** (seconds, not minutes)
- **Cheaper to run** (smarter Spot/On-Demand mix)
- **Simpler to manage** (no static node groups)

---

## 2. Why Enterprises Use Karpenter

In an environment like Victory Live — where demand for ticket sales and events can spike unpredictably — Karpenter provides the elasticity needed to maintain performance without overpaying for idle resources.

| Feature | Benefit to Enterprise | Example |
|----------|----------------------|----------|
| Dynamic instance selection | Cost-optimized scaling | Uses smaller EC2s for dev, larger for bursts |
| Multi-AZ provisioning | High availability | Deploys nodes evenly across AZs |
| Spot + On-Demand blending | Cost efficiency | Uses Spot unless reliability requires On-Demand |
| Fast provisioning | Customer responsiveness | Handles flash sales and event surges in seconds |
| Node consolidation | Operational savings | Terminates idle nodes automatically |

Karpenter shifts cluster economics from **capacity planning** to **capacity reaction**, which aligns perfectly with event-driven, latency-sensitive workloads like Victory Live’s.

---

## 3. What This Terraform Module Does

This **Karpenter IAM module** provisions all the AWS Identity and Access Management (IAM) components required for Karpenter to work securely and autonomously.

### Key Components

1. **Controller IAM Role (IRSA)**  
   - Trusted by the EKS cluster’s OIDC provider.  
   - Bound to the Karpenter controller service account (`system:serviceaccount:karpenter:karpenter`).  
   - Allows only the controller pod to assume the role using web identity federation.

   **Purpose:** Enables Karpenter to interact with EC2, SSM, and Pricing APIs securely — without granting cluster-wide IAM access.

2. **Controller IAM Policy**  
   - Grants permissions to describe EC2 resources, request instance launches, tag nodes, and read SSM parameters.  
   - Includes a minimal `iam:PassRole` permission to allow Karpenter to assign the **node role** to launched instances.

3. **Node Role and Instance Profile**  
   - Standard EC2 role with policies:  
     - `AmazonEKSWorkerNodePolicy`
     - `AmazonEKS_CNI_Policy`
     - `AmazonEC2ContainerRegistryReadOnly`
     - `AmazonSSMManagedInstanceCore`  
   - Attached to an **instance profile**, which Karpenter uses when launching new nodes.

   **Purpose:** Gives new nodes the credentials to join the cluster, pull images, connect to SSM, and report to CloudWatch.

4. **Guards and Validations**  
   - Checks that the provided `oidc_provider_arn` is valid.  
   - Sanitizes tags to comply with IAM restrictions.  
   - Uses preconditions to fail fast on invalid input.

---

## 4. IRSA and Security Design

The module integrates with the EKS module’s **OIDC provider** to implement IRSA (IAM Roles for Service Accounts). This pattern lets the Karpenter controller assume a precise IAM role **without** storing AWS credentials in pods.

### Trust Policy Structure

```hcl
"system:serviceaccount:karpenter:karpenter" → sts:AssumeRoleWithWebIdentity → arn:aws:iam::<account_id>:role/vlive-staging-karpenter-controller
```

This trust ensures only the controller pod can call AWS APIs on behalf of Karpenter. No other workloads or service accounts can impersonate it.

---

## 5. Input Variables Explained

| Variable | Description |
|-----------|-------------|
| `cluster_name` | EKS cluster name, used for tagging and reference. |
| `oidc_provider_arn` | ARN of the EKS OIDC provider for IRSA trust. |
| `service_account_name` | Karpenter controller’s ServiceAccount name (default: `karpenter`). |
| `service_account_namespace` | Namespace where the controller runs (default: `karpenter`). |
| `name` / `env` | Used for naming and tagging IAM roles (e.g., `vlive-staging-karpenter-controller`). |
| `tags` | Propagated to all resources for governance and cost allocation. |

Each input acts as a small API surface for environment-specific behavior.

---

## 6. Outputs and How They’re Used

| Output | Purpose |
|---------|----------|
| `controller_role_arn` | Annotate the Karpenter controller’s ServiceAccount in Kubernetes with this ARN. |
| `node_role_arn` | Role Karpenter assigns to newly launched EC2 nodes. |
| `node_instance_profile_name` | Passed to Karpenter’s Provisioner or NodePool for EC2 instance creation. |

### Example ServiceAccount Annotation

```yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: karpenter
  namespace: karpenter
  annotations:
    eks.amazonaws.com/role-arn: arn:aws:iam::123456789012:role/vlive-staging-karpenter-controller
```

---

## 7. How This Fits in the Victory Live Platform

- **EKS Module** – creates the cluster and OIDC identity provider.  
- **Karpenter IAM Module** – defines secure AWS roles and instance profiles for autoscaling.  
- **Argo CD App (next)** – installs the Karpenter controller and its CRDs declaratively.  
- **Kyverno & Trivy Operator** – enforce security and compliance for pods launched by Karpenter.

### Workflow

1. EKS cluster is ready → IRSA enabled.
2. Karpenter IAM module runs → provisions roles.
3. Argo CD applies the Karpenter Helm chart → controller starts.
4. Karpenter provisions new EC2 nodes dynamically.

This chain forms a **self-healing, cost-optimized Kubernetes fabric**.

---

## 8. Why This Matters

Without Karpenter, node scaling depends on pre-defined node groups and manual capacity tuning. That model can’t react to flash traffic — like a sudden surge in ticket purchases. With Karpenter:

- Victory Live only pays for what’s used.
- Scale-up happens in under a minute.
- No engineers babysit EC2 capacity.

It’s an operational and financial win.

---

## 9. Next Steps

After applying this module:

1. Install Karpenter using Argo CD or Helm.
2. Annotate the ServiceAccount with the `controller_role_arn`.
3. Create a `Provisioner` or `NodePool` manifest using the `node_instance_profile_name`.

Once verified, you’ll see Karpenter provisioning nodes dynamically in response to pod scheduling pressure:

```bash
kubectl get nodes -l karpenter.sh/provisioner-name=default
```

That’s when you know your cluster is **officially self-scaling.**
