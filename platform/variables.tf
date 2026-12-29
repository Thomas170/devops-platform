variable "environment" {
  description = "Nom de l'environnement"
  type        = string
}

variable "vpc_cidr" {
  description = "Plage d'adresses du VPC"
  type        = string
}

variable "azs" {
  description = "Zones de disponibilité"
  type        = list(string)
}

variable "public_subnet_cidrs" {
  description = "CIDR des subnets publics, un par AZ"
  type        = list(string)
}

variable "private_subnet_cidrs" {
  description = "CIDR des subnets privés, un par AZ"
  type        = list(string)
}

variable "enable_nat_gateway" {
  description = "Active la NAT Gateway (payante à l'heure)"
  type        = bool
  default     = false
}
variable "enable_web_demo" {
  description = "Déploie la démo EC2 (ALB + ASG), payante à l'heure"
  type        = bool
  default     = false

  # Les instances privées ont besoin de la NAT pour installer Docker et tirer l'image
  validation {
    condition     = !var.enable_web_demo || var.enable_nat_gateway
    error_message = "enable_web_demo nécessite enable_nat_gateway = true."
  }
}

variable "web_image" {
  description = "Image Docker de l'API déployée sur les instances"
  type        = string
  default     = "ghcr.io/thomas170/devops-platform/api:latest"
}

variable "enable_static_site" {
  description = "Déploie le front statique sur S3 + CloudFront"
  type        = bool
  default     = false
}

variable "enable_api_lambda" {
  description = "Déploie l'API en Lambda derrière CloudFront (/api/*)"
  type        = bool
  default     = false

  # L'API n'a pas d'URL publique à elle : elle n'est joignable qu'à travers CloudFront
  validation {
    condition     = !var.enable_api_lambda || var.enable_static_site
    error_message = "enable_api_lambda nécessite enable_static_site = true."
  }
}
