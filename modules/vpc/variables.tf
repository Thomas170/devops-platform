variable "name" {
  description = "Préfixe des noms de ressources (ex. dev)"
  type        = string
}

variable "cidr_block" {
  description = "Plage d'adresses du VPC"
  type        = string
}

variable "azs" {
  description = "Zones de disponibilité utilisées"
  type        = list(string)
}

variable "public_subnet_cidrs" {
  description = "Un CIDR de subnet public par AZ, dans le même ordre que azs"
  type        = list(string)
}

variable "private_subnet_cidrs" {
  description = "Un CIDR de subnet privé par AZ, dans le même ordre que azs"
  type        = list(string)
}