variable "name" {
  description = "Préfixe des noms de ressources (ex. dev)"
  type        = string
}

variable "vpc_id" {
  description = "ID du VPC"
  type        = string
}

variable "public_subnet_ids" {
  description = "Subnets publics de l'ALB (au moins 2 AZ)"
  type        = list(string)
}

variable "private_subnet_ids" {
  description = "Subnets privés des instances"
  type        = list(string)
}

variable "image" {
  description = "Image Docker de l'API (doit être tirable sans authentification)"
  type        = string
}

variable "app_port" {
  description = "Port de l'API sur l'instance (port du target group)"
  type        = number
  default     = 8000
}

variable "instance_type" {
  description = "Type d'instance (ARM / Graviton)"
  type        = string
  default     = "t4g.micro"
}

variable "min_size" {
  description = "Nombre minimal d'instances"
  type        = number
  default     = 2
}

variable "max_size" {
  description = "Nombre maximal d'instances"
  type        = number
  default     = 4
}

variable "desired_capacity" {
  description = "Nombre d'instances souhaité au départ"
  type        = number
  default     = 2
}
