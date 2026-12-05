variable "github_owner" {
  description = "Propriétaire du dépôt GitHub (nom)"
  type        = string
}

variable "github_owner_id" {
  description = "Identifiant numérique du propriétaire du dépôt"
  type        = string
}

variable "github_repo" {
  description = "Nom du dépôt GitHub"
  type        = string
}

variable "github_repo_id" {
  description = "Identifiant numérique du dépôt"
  type        = string
}

variable "role_name" {
  description = "Nom du rôle IAM assumé par la CI pour le plan"
  type        = string
  default     = "github-actions-plan"
}

variable "state_bucket_arn" {
  description = "ARN du bucket S3 qui contient le state Terraform"
  type        = string
}