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
  aws_region = "us-east-2"
  domain     = "preview.example.com"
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
