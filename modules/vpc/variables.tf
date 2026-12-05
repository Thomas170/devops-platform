variable "name" {
  description = "Préfixe des noms de ressources (ex. dev)"
  type        = string
}

variable "cidr_block" {
  description = "Plage d'adresses du VPC"
  type        = string

  validation {
    condition     = can(cidrhost(var.cidr_block, 0))
    error_message = "cidr_block doit être un CIDR IPv4 valide, par exemple 10.0.0.0/16."
  }
}

variable "azs" {
  description = "Zones de disponibilité utilisées"
  type        = list(string)
}

variable "public_subnet_cidrs" {
  description = "Un CIDR de subnet public par AZ, dans le même ordre que azs"
  type        = list(string)

  validation {
    condition     = alltrue([for c in var.public_subnet_cidrs : can(cidrhost(c, 0))])
    error_message = "Chaque élément de public_subnet_cidrs doit être un CIDR valide."
  }
}

variable "private_subnet_cidrs" {
  description = "Un CIDR de subnet privé par AZ, dans le même ordre que azs"
  type        = list(string)

  validation {
    condition     = alltrue([for c in var.private_subnet_cidrs : can(cidrhost(c, 0))])
    error_message = "Chaque élément de private_subnet_cidrs doit être un CIDR valide."
  }
}

variable "enable_nat_gateway" {
  description = "Crée une NAT Gateway pour l'accès Internet sortant des subnets privés (payante à l'heure)"
  type        = bool
  default     = false
}