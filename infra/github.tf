# An AWS account can hold only one provider for GitHub, so look it up if it already exists.
resource "aws_iam_openid_connect_provider" "github_oidc" {
  count          = var.create_github_provider ? 1 : 0
  client_id_list = ["sts.amazonaws.com"]
  url            = "https://token.actions.githubusercontent.com"
}

data "aws_iam_openid_connect_provider" "existing" {
  count = var.create_github_provider ? 0 : 1
  url   = "https://token.actions.githubusercontent.com"
}

# Keeps the provider in installs from before create_github_provider was added.
moved {
  from = aws_iam_openid_connect_provider.github_oidc
  to   = aws_iam_openid_connect_provider.github_oidc[0]
}

locals {
  github_provider_arn = var.create_github_provider ? aws_iam_openid_connect_provider.github_oidc[0].arn : data.aws_iam_openid_connect_provider.existing[0].arn
}

data "aws_iam_policy_document" "trust_policy" {
  for_each = var.applied_repos
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      identifiers = [local.github_provider_arn]
      type        = "Federated"
    }
    condition {
      test     = "StringEquals"
      values   = ["sts.amazonaws.com"]
      variable = "token.actions.githubusercontent.com:aud"
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = ["${each.value.github_subject}:pull_request"]
    }
  }
}

data "aws_iam_policy_document" "write" {
  for_each = var.applied_repos
  statement {
    # allow write access, PUT/DELETE on OWNED s3 objects
    actions = [
      "s3:PutObject",
      "s3:DeleteObject"
    ]
    resources = ["${aws_s3_bucket.previews.arn}/${each.key}/pr-*"]
  }

  statement {
    # allow listing objects for OWNED prefixes to delete old objects
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.previews.arn]
    condition {
      test     = "StringLike"
      values   = ["${each.key}/pr-*"]
      variable = "s3:prefix"
    }
  }
}

resource "aws_iam_role" "deploy" {
  for_each           = var.applied_repos
  name               = "previewlet-${each.key}"
  assume_role_policy = data.aws_iam_policy_document.trust_policy[each.key].json
}

resource "aws_iam_role_policy" "deploy" {
  for_each = var.applied_repos
  policy   = data.aws_iam_policy_document.write[each.key].json
  role     = aws_iam_role.deploy[each.key].id
}
