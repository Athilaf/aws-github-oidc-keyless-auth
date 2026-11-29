data "aws_caller_identity" "current" {}

resource "aws_iam_openid_connect_provider" "github" {
  url             = "https://token.actions.githubusercontent.com"
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = [var.oidc_thumbprint]
}

# Trust policy: only a workflow run on the exact repo + branch below, calling AWS on behalf of
# this specific OIDC provider, may assume this role. This is the control that replaces a static
# access key — scope it as tightly as the pipeline allows.
data "aws_iam_policy_document" "trust" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["repo:${var.github_org}/${var.github_repo}:ref:refs/heads/${var.github_branch}"]
    }
  }
}

resource "aws_iam_role" "github_actions" {
  name               = var.role_name
  assume_role_policy = data.aws_iam_policy_document.trust.json

  # Optional, but a sane default: force every assumed session to re-authenticate every hour
  # rather than persisting a long session.
  max_session_duration = 3600
}

# Least-privilege example policy. Replace with whatever the pipeline genuinely needs — this is
# intentionally narrow (read-only access to a specific set of secrets) rather than a broad
# "PowerUser"-style grant, which is the mistake static long-lived keys tend to accumulate over
# time.
data "aws_iam_policy_document" "permissions" {
  count = length(var.allowed_secret_arns) > 0 ? 1 : 0

  statement {
    effect    = "Allow"
    actions   = ["secretsmanager:GetSecretValue"]
    resources = var.allowed_secret_arns
  }
}

resource "aws_iam_role_policy" "github_actions" {
  count  = length(var.allowed_secret_arns) > 0 ? 1 : 0
  name   = "${var.role_name}-permissions"
  role   = aws_iam_role.github_actions.id
  policy = data.aws_iam_policy_document.permissions[0].json
}
