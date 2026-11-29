output "tfstate_bucket_name" {
  description = "Nom du bucket S3 du state Terraform"
  value       = aws_s3_bucket.tfstate.bucket
}