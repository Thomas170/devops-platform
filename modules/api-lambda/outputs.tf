output "function_name" {
  description = "Nom de la fonction Lambda"
  value       = aws_lambda_function.api.function_name
}

output "function_url_domain" {
  description = "Domaine de la Function URL, utilisé comme origine CloudFront"
  value       = trimsuffix(trimprefix(aws_lambda_function_url.api.function_url, "https://"), "/")
}
