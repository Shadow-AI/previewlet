resource "aws_iam_openid_connect_provider" "github_oidc" {
  client_id_list = ["sts.amazonaws.com"]
  url            = "https://token.actions.githubusercontent.com"
}

data "aws_iam_policy_document" "trust_policy" {
  for_each = var.applied_repos
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      identifiers = [aws_iam_openid_connect_provider.github_oidc.arn]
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
