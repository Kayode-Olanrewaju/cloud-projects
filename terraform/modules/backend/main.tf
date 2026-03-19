locals {
  bucket_name = "${var.name}-${var.region}"
  tags        = merge(var.tags, { Name = var.name, Module = "tf_backend" })
}

# S3 bucket for Terraform state (private, versioned, encryption, public-blocked)
resource "aws_s3_bucket" "state" {
  bucket        = local.bucket_name
  force_destroy = var.force_destroy
  tags          = local.tags
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = var.kms_key_arn != "" ? "aws:kms" : "AES256"
      kms_master_key_id = var.kms_key_arn != "" ? var.kms_key_arn : null
    }
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket                  = aws_s3_bucket.state.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_policy" "deny_insecure_transport" {
  bucket = aws_s3_bucket.state.id
  policy = data.aws_iam_policy_document.deny_http.json
}

data "aws_iam_policy_document" "deny_http" {
  statement {
    sid     = "DenyInsecureTransport"
    effect  = "Deny"
    actions = ["s3:*"]
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    resources = [
      aws_s3_bucket.state.arn,
      "${aws_s3_bucket.state.arn}/*"
    ]
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }
}

# Lifecycle to move noncurrent versions after N days (keeps costs sane)
resource "aws_s3_bucket_lifecycle_configuration" "state" {
  bucket = aws_s3_bucket.state.id
  rule {
    id     = "noncurrent-transition"
    status = "Enabled"
    noncurrent_version_transition {
      noncurrent_days = var.lifecycle_days_noncurrent
      storage_class   = "STANDARD_IA"
    }
  }
}

# DynamoDB lock table (state locking)
resource "aws_dynamodb_table" "lock" {
  name         = "${var.name}-lock"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "LockID"
  attribute {
    name = "LockID"
    type = "S"
  }
  tags = local.tags
}

# Safety checks
resource "null_resource" "guards" {
  lifecycle {
    precondition {
      condition     = length(regexall("^[a-z0-9.-]{3,63}$", local.bucket_name)) > 0
      error_message = "Bucket name must be lowercase 3–63 chars (letters, digits, dot, dash)."
    }
  }
}
