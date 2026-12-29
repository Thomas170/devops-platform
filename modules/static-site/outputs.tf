output "url" {
  description = "URL publique du site (HTTPS)"
  value       = "https://${aws_cloudfront_distribution.site.domain_name}"
}

output "distribution_id" {
  description = "ID de la distribution CloudFront (pour une invalidation)"
  value       = aws_cloudfront_distribution.site.id
}

output "bucket_name" {
  description = "Nom du bucket S3 du site"
  value       = aws_s3_bucket.site.id
}

output "distribution_arn" {
  description = "ARN de la distribution (autorisée à appeler l'API Lambda)"
  value       = aws_cloudfront_distribution.site.arn
}
