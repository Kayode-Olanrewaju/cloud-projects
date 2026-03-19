locals {
  name = "${var.name}-${var.env}"

  // Derive one public + one private subnet per AZ using deterministic cidrsubnet math
  public_subnet_cidrs  = var.create_public_subnets ? [
    for i, _ in var.azs : cidrsubnet(var.cidr, var.public_newbits, i)
  ] : []

  private_subnet_cidrs = [
    for i, _ in var.azs : cidrsubnet(var.cidr, var.private_newbits, i + 100)
  ]

  common_tags = merge(var.tags, {
    Name        = local.name
    Environment = var.env
    Module      = "vpc"
  })
}

resource "aws_vpc" "this" {
  cidr_block           = var.cidr
  enable_dns_hostnames = true   # needed required for EKS, service discovery, etc.
  enable_dns_support   = true   # needed for DNS resolution
  tags                 = merge(local.common_tags, { Name = "${local.name}-vpc" })

  lifecycle {
    postcondition {
      condition     = self.enable_dns_support && self.enable_dns_hostnames
      error_message = "VPC must have DNS support/hostnames enabled."
    }
  }
}

resource "aws_internet_gateway" "this" {
  count  = var.create_public_subnets ? 1 : 0
  vpc_id = aws_vpc.this.id
  tags   = merge(local.common_tags, { Name = "${local.name}-igw" })
}

# Public subnets (one per AZ)
resource "aws_subnet" "public" {
  count                   = var.create_public_subnets ? length(var.azs) : 0
  vpc_id                  = aws_vpc.this.id
  cidr_block              = local.public_subnet_cidrs[count.index]
  availability_zone       = var.azs[count.index]
  map_public_ip_on_launch = true
  tags = merge(local.common_tags, {
    Name = "${local.name}-public-${count.index + 1}"
    Tier = "public"
  })
}

resource "aws_route_table" "public" {
  count  = var.create_public_subnets ? 1 : 0
  vpc_id = aws_vpc.this.id
  tags   = merge(local.common_tags, { Name = "${local.name}-public-rt" })
}

resource "aws_route" "public_0_default" {
  count                  = var.create_public_subnets ? 1 : 0
  route_table_id         = aws_route_table.public[0].id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.this[0].id
}

resource "aws_route_table_association" "public" {
  count          = var.create_public_subnets ? length(aws_subnet.public) : 0
  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public[0].id
}

# NAT gateways: optional cost-saver (single) or HA (per-AZ)
resource "aws_eip" "nat" {
  count      = var.enable_nat_gateway && var.create_public_subnets ? (var.single_nat_gateway ? 1 : length(var.azs)) : 0
  domain     = "vpc"
  depends_on = [aws_internet_gateway.this]
  tags       = merge(local.common_tags, { Name = "${local.name}-nat-eip-${count.index + 1}" })
}

resource "aws_nat_gateway" "this" {
  count         = length(aws_eip.nat)
  allocation_id = aws_eip.nat[count.index].id
  subnet_id     = aws_subnet.public[var.single_nat_gateway ? 0 : count.index].id
  tags          = merge(local.common_tags, { Name = "${local.name}-nat-${count.index + 1}" })
}

# Private subnets + route tables per AZ
resource "aws_subnet" "private" {
  count             = length(var.azs)
  vpc_id            = aws_vpc.this.id
  cidr_block        = local.private_subnet_cidrs[count.index]
  availability_zone = var.azs[count.index]
  tags = merge(local.common_tags, {
    Name = "${local.name}-private-${count.index + 1}"
    Tier = "private"
  })
}

resource "aws_route_table" "private" {
  count  = length(var.azs)
  vpc_id = aws_vpc.this.id
  tags   = merge(local.common_tags, { Name = "${local.name}-private-rt-${count.index + 1}" })
}

resource "aws_route" "private_0_default" {
  count                  = var.enable_nat_gateway ? length(var.azs) : 0
  route_table_id         = aws_route_table.private[count.index].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.this[var.single_nat_gateway ? 0 : count.index].id
}

resource "aws_route_table_association" "private" {
  count          = length(var.azs)
  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private[count.index].id
}

# VPC Flow Logs (CloudWatch)
resource "aws_cloudwatch_log_group" "flow" {
  count             = var.enable_flow_logs ? 1 : 0
  name              = "/aws/vpc/${local.name}/flow-logs"
  retention_in_days = var.flow_logs_retention_days
  tags              = local.common_tags
}

resource "aws_iam_role" "flow" {
  count              = var.enable_flow_logs ? 1 : 0
  name               = "${local.name}-flowlogs-role"
  assume_role_policy = data.aws_iam_policy_document.flow_assume.json
  tags               = local.common_tags
}

data "aws_iam_policy_document" "flow_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["vpc-flow-logs.amazonaws.com"]
    }
  }
}

resource "aws_iam_role_policy" "flow" {
  count  = var.enable_flow_logs ? 1 : 0
  name   = "${local.name}-flowlogs-policy"
  role   = aws_iam_role.flow[0].id
  policy = data.aws_iam_policy_document.flow_policy.json
}

data "aws_iam_policy_document" "flow_policy" {
  statement {
    actions = ["logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogGroups", "logs:DescribeLogStreams"]
    resources = [
      aws_cloudwatch_log_group.flow[0].arn,
      "${aws_cloudwatch_log_group.flow[0].arn}:*"
    ]
  }
}

resource "aws_flow_log" "this" {
  count                = var.enable_flow_logs ? 1 : 0
  log_destination      = aws_cloudwatch_log_group.flow[0].arn
  log_destination_type = "cloud-watch-logs"
  iam_role_arn         = aws_iam_role.flow[0].arn
  traffic_type         = "ALL"
  vpc_id               = aws_vpc.this.id
  tags                 = merge(local.common_tags, { Name = "${local.name}-flowlogs" })
}

# Guardrails
resource "null_resource" "prechecks" {
  triggers = {
    azs_len                 = length(var.azs)
    create_public_subnets   = tostring(var.create_public_subnets)
    enable_nat_gateway      = tostring(var.enable_nat_gateway)
    single_nat_gateway      = tostring(var.single_nat_gateway)
  }

  lifecycle {
    precondition {
      condition     = length(var.azs) >= 2
      error_message = "At least two AZs required."
    }
    precondition {
      condition     = var.enable_nat_gateway == false || var.create_public_subnets == true
      error_message = "NAT requires public subnets + IGW. Set create_public_subnets=true."
    }
    postcondition {
      condition     = length(aws_subnet.private) == length(var.azs)
      error_message = "Private subnet count must equal AZ count."
    }
  }
}

