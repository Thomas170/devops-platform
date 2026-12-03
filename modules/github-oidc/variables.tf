variable "github_repository" {
  description = "Dépôt autorisé, au format owner/repo"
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