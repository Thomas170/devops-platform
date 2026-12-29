variable "name" {
  description = "Préfixe des noms de ressources (ex. dev)"
  type        = string
}

variable "package_path" {
  description = "Chemin du paquet zip de la Lambda (créé par make lambda-package)"
  type        = string
}

variable "cloudfront_distribution_arn" {
  description = "ARN de la distribution CloudFront autorisée à appeler la Lambda"
  type        = string
}

variable "memory_size" {
  description = "Mémoire de la Lambda en Mo (le CPU alloué est proportionnel)"
  type        = number
  default     = 256
}

variable "timeout" {
  description = "Durée maximale d'une invocation en secondes"
  type        = number
  default     = 10
}
