variable "github_org" {
  description = "GitHub organization or username that owns the repository."
  type        = string
}

variable "github_repo" {
  description = "Repository name (without org/user prefix) that is allowed to assume the role."
  type        = string
}

variable "github_branch" {
  description = "Branch allowed to assume the role. Use a wildcard pattern for tags/PRs if needed."
  type        = string
  default     = "main"
}

variable "role_name" {
  description = "Name of the IAM role that GitHub Actions will assume."
  type        = string
  default     = "github-actions-oidc-role"
}

variable "allowed_secret_arns" {
  description = <<-EOT
    Secrets Manager ARNs (or ARN patterns) the role is allowed to read. This is the
    least-privilege boundary for this example — adapt the policy in main.tf to whatever your
    pipeline actually needs (S3, ECR, ECS deploy, etc.); do not grant broader access than the
    specific action requires.
  EOT
  type        = list(string)
  default     = []
}

variable "oidc_thumbprint" {
  description = <<-EOT
    SHA1 thumbprint of GitHub's OIDC provider TLS certificate. GitHub has rotated this
    certificate before, which changes the correct value. Verify the current thumbprint against
    AWS/GitHub's current documentation before applying — do not trust this default blindly.
  EOT
  type        = string
  default     = "6938fd4d98bab03faadb97b34396831e3780aea1"
}
