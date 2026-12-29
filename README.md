# previewlet

Gives every pull request its own preview URL, hosted on my own AWS account with S3 and CloudFront. This is a work in progress.

## Good to know

### Repo names must match

Each key in `applied_repos` (in `terraform.tfvars`) must exactly match that repo's short name on GitHub:

```hcl
applied_repos = {
  "my-site" = {
    expiry_days    = 7
    github_subject = "repo:octo-org@1/my-site@2"
  }
}
```

The workflow uploads to an S3 folder named after the GitHub repo (`github.event.repository.name`). The deploy role can only write to the folder named after the key. If the two differ, the upload fails with "Access Denied".

### How uploads work

Each run uploads in two steps:

1. `aws s3 cp --recursive` re-uploads every file, even unchanged ones. This restarts the expiry clock on each file.
2. `aws s3 sync --delete` removes files in that PR's folder that are no longer in the new build.
