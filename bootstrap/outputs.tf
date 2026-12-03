output "tfstate_bucket_name" {
  description = "Nom du bucket S3 du state Terraform"
  value       = aws_s3_bucket.tfstate.bucket
}

output "github_actions_plan_role_arn" {
  description = "ARN du rôle IAM utilisé par GitHub Actions pour le plan"
  value       = module.github_oidc.role_arn
}