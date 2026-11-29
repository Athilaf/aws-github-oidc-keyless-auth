output "role_arn" {
  description = "ARN of the IAM role GitHub Actions should assume (role-to-assume in the workflow)."
  value       = aws_iam_role.github_actions.arn
}

output "oidc_provider_arn" {
  description = "ARN of the registered GitHub OIDC provider."
  value       = aws_iam_openid_connect_provider.github.arn
}
