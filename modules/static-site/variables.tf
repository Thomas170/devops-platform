variable "name" {
  description = "Préfixe des noms de ressources (ex. dev)"
  type        = string
}

variable "source_dir" {
  description = "Dossier contenant les fichiers statiques du site (index.html, css, js...)"
  type        = string
}

variable "html_cache_seconds" {
  description = "Durée de cache des fichiers (navigateur et CloudFront). Courte car index.html n'a pas de nom versionné"
  type        = number
  default     = 60
}

variable "api_origin_domain" {
  description = "Domaine de l'API (Function URL Lambda) servie sous /api/*. null = pas d'API"
  type        = string
  default     = null
}
