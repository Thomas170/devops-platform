output "role_arn" {
  description = "ARN du rôle à assumer dans GitHub Actions"
  value       = aws_iam_role.plan.arn
}