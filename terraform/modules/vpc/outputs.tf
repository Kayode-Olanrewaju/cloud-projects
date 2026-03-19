output "vpc_id" {
  value       = aws_vpc.this.id
  description = "VPC ID"
}

output "vpc_cidr" {
  value       = aws_vpc.this.cidr_block
  description = "VPC CIDR"
}

output "public_subnet_ids" {
  value       = aws_subnet.public[*].id
  description = "Public subnet IDs (may be empty if disabled)"
}

output "private_subnet_ids" {
  value       = aws_subnet.private[*].id
  description = "Private subnet IDs"
}

output "public_route_table_id" {
  value       = length(aws_route_table.public) > 0 ? aws_route_table.public[0].id : null
  description = "Public route table ID (nullable)"
}

output "private_route_table_ids" {
  value       = aws_route_table.private[*].id
  description = "Private route table IDs"
}

output "nat_gateway_ids" {
  value       = aws_nat_gateway.this[*].id
  description = "NAT gateway IDs (empty if disabled)"
}
