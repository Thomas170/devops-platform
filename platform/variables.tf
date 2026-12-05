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