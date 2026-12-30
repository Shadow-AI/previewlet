# Plans the whole configuration against a fake AWS. It catches broken references
# and bad expressions, but not settings that only the real AWS would reject.
mock_provider "aws" {
  # Resources that take a policy check that it is valid JSON.
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

variables {
  domain = "preview.example.com"
  applied_repos = {
    site = {
      expiry_days    = 30
      github_subject = "repo:octo-org@1/site@2"
    }
    blog = {
      github_subject = "repo:octo-org@1/blog@3"
    }
  }
}

run "plans_without_errors" {
  command = plan
}

run "rejects_zero_expiry" {
  command = plan

  variables {
    applied_repos = {
      site = {
        expiry_days    = 0
        github_subject = "repo:octo-org@1/site@2"
      }
    }
  }

  expect_failures = [var.applied_repos]
}

run "rejects_fractional_expiry" {
  command = plan

  variables {
    applied_repos = {
      site = {
        expiry_days    = 1.5
        github_subject = "repo:octo-org@1/site@2"
      }
    }
  }

  expect_failures = [var.applied_repos]
}

run "rejects_name_uppercase" {
  command = plan

  variables {
    applied_repos = {
      "My-Site" = { github_subject = "repo:octo-org@1/site@2" }
    }
  }

  expect_failures = [var.applied_repos]
}

run "rejects_name_dot" {
  command = plan

  variables {
    applied_repos = {
      "my.site" = { github_subject = "repo:octo-org@1/site@2" }
    }
  }

  expect_failures = [var.applied_repos]
}

run "rejects_name_underscore" {
  command = plan

  variables {
    applied_repos = {
      "my_site" = { github_subject = "repo:octo-org@1/site@2" }
    }
  }

  expect_failures = [var.applied_repos]
}

run "rejects_name_trailing_dash" {
  command = plan

  variables {
    applied_repos = {
      "site-" = { github_subject = "repo:octo-org@1/site@2" }
    }
  }

  expect_failures = [var.applied_repos]
}

run "rejects_name_too_long" {
  command = plan

  variables {
    applied_repos = {
      "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" = { github_subject = "repo:octo-org@1/site@2" }
    }
  }

  expect_failures = [var.applied_repos]
}

run "accepts_longest_name" {
  command = plan

  variables {
    applied_repos = {
      "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" = { github_subject = "repo:octo-org@1/site@2" }
    }
  }
}

run "creates_github_provider" {
  command = plan

  override_resource {
    target          = aws_iam_openid_connect_provider.github_oidc
    override_during = plan
    values          = { arn = "arn:aws:iam::123456789012:oidc-provider/created" }
  }

  assert {
    condition     = length(aws_iam_openid_connect_provider.github_oidc) == 1
    error_message = "Expected 1 created providers."
  }

  assert {
    condition     = length(data.aws_iam_openid_connect_provider.existing) == 0
    error_message = "Expected 0 looked-up providers."
  }

  assert {
    condition = alltrue([
      for policy in data.aws_iam_policy_document.trust_policy :
      one(policy.statement[0].principals).identifiers == toset(["arn:aws:iam::123456789012:oidc-provider/created"])
    ])
    error_message = "Every deploy role must trust the created provider."
  }
}

run "uses_existing_github_provider" {
  command = plan

  variables {
    create_github_provider = false
  }

  override_data {
    target = data.aws_iam_openid_connect_provider.existing
    values = { arn = "arn:aws:iam::123456789012:oidc-provider/existing" }
  }

  assert {
    condition     = length(aws_iam_openid_connect_provider.github_oidc) == 0
    error_message = "Expected 0 created providers."
  }

  assert {
    condition     = length(data.aws_iam_openid_connect_provider.existing) == 1
    error_message = "Expected 1 looked-up providers."
  }

  assert {
    condition = alltrue([
      for policy in data.aws_iam_policy_document.trust_policy :
      one(policy.statement[0].principals).identifiers == toset(["arn:aws:iam::123456789012:oidc-provider/existing"])
    ])
    error_message = "Every deploy role must trust the existing provider."
  }
}
