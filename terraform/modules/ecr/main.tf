locals {
  has_pull = length(var.pull_principals_arns) > 0
  has_push = length(var.push_principals_arns) > 0
  encryption_type = var.kms_key_arn != "" ? "KMS" : "AES256"
  common_tags     = merge(var.tags, { Module = "ecr", Name = var.name })
}

resource "aws_ecr_repository" "this" {
  name                 = var.name
  image_tag_mutability = var.image_tag_mutability
  force_delete         = var.force_delete

  encryption_configuration {
    encryption_type = local.encryption_type
    kms_key         = var.kms_key_arn != "" ? var.kms_key_arn : null
  }

  image_scanning_configuration {
    scan_on_push = var.scan_on_push
  }

  tags = local.common_tags

  lifecycle {
    postcondition {
      condition     = self.encryption_configuration[0].encryption_type == local.encryption_type
      error_message = "ECR encryption type drifted from desired setting."
    }
  }
}

# Lifecycle policy: keep last N tagged; expire untagged after X days
resource "aws_ecr_lifecycle_policy" "this" {
  repository = aws_ecr_repository.this.name
  policy = jsonencode({
    rules = concat(
      length(var.tag_prefix_list) > 0 ? [
        {
          rulePriority = 10
          description  = "Keep only the last ${var.lifecycle_keep_last} tagged images"
          selection = {
            tagStatus     = "tagged"
            tagPrefixList = var.tag_prefix_list
            countType     = "imageCountMoreThan"
            countNumber   = var.lifecycle_keep_last
          }
          action = { type = "expire" }
        }
      ] : [],
      var.expire_untagged_after_days > 0 ? [
        {
          rulePriority = 20
          description  = "Expire untagged images older than ${var.expire_untagged_after_days} days"
          selection = {
            tagStatus   = "untagged"
            countType   = "sinceImagePushed"
            countUnit   = "days"
            countNumber = var.expire_untagged_after_days
          }
          action = { type = "expire" }
        }
      ] : []
    )
  })
}

# Repository policy for cross-account PUSH/PULL
data "aws_iam_policy_document" "repo_policy" {
    count = (local.has_pull || local.has_push) ? 1 : 0

  dynamic "statement" {
   for_each = local.has_pull ? [1] : []
    content {
      sid     = "AllowCrossAccountPull"
      effect  = "Allow"
      actions = [
        "ecr:BatchCheckLayerAvailability",
        "ecr:GetDownloadUrlForLayer",
        "ecr:BatchGetImage",
        "ecr:DescribeImages",
        "ecr:ListImages",
        "ecr:DescribeRepositories",
        "ecr:GetRepositoryPolicy"
      ]
      principals {
        type        = "AWS"
        identifiers = var.pull_principals_arns
      }
      resources = [aws_ecr_repository.this.arn]
    }
  }

  dynamic "statement" {
    for_each = length(var.push_principals_arns) > 0 ? [1] : []
    content {
      sid     = "AllowCrossAccountPush"
      effect  = "Allow"
      actions = [
        "ecr:BatchCheckLayerAvailability",
        "ecr:GetDownloadUrlForLayer",
        "ecr:BatchGetImage",
        "ecr:DescribeImages",
        "ecr:ListImages",
        "ecr:DescribeRepositories",
        "ecr:GetRepositoryPolicy",
        "ecr:PutImage",
        "ecr:InitiateLayerUpload",
        "ecr:UploadLayerPart",
        "ecr:CompleteLayerUpload"
      ]
      principals {
        type        = "AWS"
        identifiers = var.push_principals_arns
      }
      resources = [aws_ecr_repository.this.arn]
    }
  }
}

resource "aws_ecr_repository_policy" "this" {
  count      = (local.has_pull || local.has_push) ? 1 : 0
  repository = aws_ecr_repository.this.name
  policy     = data.aws_iam_policy_document.repo_policy[0].json
}

# Guardrail: if kms_key_arn provided, ensure ARN format looks right
resource "null_resource" "guards" {
  triggers = { kms = var.kms_key_arn }
  lifecycle {
    precondition {
      condition     = var.kms_key_arn == "" || can(regex("^arn:aws:kms:[a-z0-9-]+:\\d{12}:key\\/.+", var.kms_key_arn))
      error_message = "kms_key_arn must be a valid CMK ARN or left empty."
    }
  }
}
