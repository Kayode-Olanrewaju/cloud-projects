locals {
  base_name   = "${var.name}-${var.env}"
  common_tags = merge(var.tags, { Name = "${local.base_name}-karpenter", Environment = var.env, Module = "karpenter_iam" })
  sa_sub = "system:serviceaccount:${var.service_account_namespace}:${var.service_account_name}"
}

# -------- Controller IRSA role --------
data "aws_iam_policy_document" "karpenter_controller_trust" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [var.oidc_provider_arn]
    }
    condition {
      test     = "StringEquals"
      variable = "${replace(var.oidc_provider_arn, "/arn:aws:iam::\\d+:oidc-provider\\//", "")}:sub"
      values   = [local.sa_sub]
    }
    condition {
      test     = "StringEquals"
      variable = "${replace(var.oidc_provider_arn, "/arn:aws:iam::\\d+:oidc-provider\\//", "")}:aud"
      values   = ["sts.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "karpenter_controller" {
  name               = "${local.base_name}-karpenter-controller"
  assume_role_policy = data.aws_iam_policy_document.karpenter_controller_trust.json
  tags               = local.common_tags
}

# Controller policy (scoped per AWS docs, minimal but complete)
data "aws_iam_policy_document" "karpenter_controller" {
  # Describe & read-only
  statement {
    effect = "Allow"
    actions = [
      "ec2:Describe*",
      "ssm:GetParameter",
      "pricing:GetProducts"
    ]
    resources = ["*"]
  }

  # Launch / tag / terminate instances & LT
  statement {
    effect = "Allow"
    actions = [
      "ec2:RunInstances",
      "ec2:CreateLaunchTemplate",
      "ec2:DeleteLaunchTemplate",
      "ec2:CreateTags",
      "ec2:TerminateInstances",
      "ec2:CreateFleet"
    ]
    resources = ["*"]
  }

  # Pass the Karpenter node role to EC2
  statement {
    effect = "Allow"
    actions = ["iam:PassRole"]
    resources = [aws_iam_role.karpenter_node.arn]
  }
}

resource "aws_iam_policy" "karpenter_controller" {
  name        = "${local.base_name}-karpenter-controller"
  description = "Permissions for Karpenter controller to provision EC2 capacity"
  policy      = data.aws_iam_policy_document.karpenter_controller.json
  tags        = local.common_tags
}

resource "aws_iam_role_policy_attachment" "karpenter_controller_attach" {
  role       = aws_iam_role.karpenter_controller.name
  policy_arn = aws_iam_policy.karpenter_controller.arn
}

# -------- Node role & instance profile (used by nodes Karpenter launches) --------
data "aws_iam_policy_document" "node_trust" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "karpenter_node" {
  name               = "${local.base_name}-karpenter-node"
  assume_role_policy = data.aws_iam_policy_document.node_trust.json
  tags               = local.common_tags
}

# Attach standard managed policies for EKS worker nodes
resource "aws_iam_role_policy_attachment" "node_worker" {
  role       = aws_iam_role.karpenter_node.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy"
}

resource "aws_iam_role_policy_attachment" "node_cni" {
  role       = aws_iam_role.karpenter_node.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
}

resource "aws_iam_role_policy_attachment" "node_ecr" {
  role       = aws_iam_role.karpenter_node.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
}

resource "aws_iam_role_policy_attachment" "node_ssm" {
  role       = aws_iam_role.karpenter_node.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_instance_profile" "karpenter_node" {
  name = "${local.base_name}-karpenter-node"
  role = aws_iam_role.karpenter_node.name
  tags = local.common_tags
}

# Guardrails
resource "null_resource" "guards" {
  lifecycle {
    precondition {
      condition     = can(regex("^arn:aws:iam::\\d{12}:oidc-provider\\/.+", var.oidc_provider_arn))
      error_message = "oidc_provider_arn must be a valid IAM OIDC provider ARN."
    }
  }
}
