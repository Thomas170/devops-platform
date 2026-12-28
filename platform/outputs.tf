output "vpc_id" {
  description = "ID du VPC dev"
  value       = module.vpc.vpc_id
}

output "public_subnet_ids" {
  description = "IDs des subnets publics"
  value       = module.vpc.public_subnet_ids
}

output "private_subnet_ids" {
  description = "IDs des subnets privés"
  value       = module.vpc.private_subnet_ids
}
output "web_url" {
  description = "URL de la démo EC2 (null si désactivée)"
  value       = var.enable_web_demo ? module.web[0].alb_url : null
}

output "site_url" {
  description = "URL publique du front (null si désactivé)"
  value       = var.enable_static_site ? module.static_site[0].url : null
}
