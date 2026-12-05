output "vpc_id" {
  value = aws_vpc.this.id
}

output "public_subnet_ids" {
  value = [for s in aws_subnet.public : s.id]
}

output "private_subnet_ids" {
  value = [for s in aws_subnet.private : s.id]
}

output "nat_gateway_id" {
  description = "ID de la NAT Gateway (null si désactivée)"
  value       = var.enable_nat_gateway ? aws_nat_gateway.this[0].id : null
}