# previewlet

Gives every pull request its own preview URL, hosted on your own AWS account with S3 and CloudFront. This is a work in progress.

## GitHub repo setup

The workflow needs five values in each repo that gets previews:

| Name | Type | Value |
|---|---|---|
| `PREVIEWLET_AWS_ROLE_ARN` | Secret | That repo's ARN in the `roles` output |
| `PREVIEWLET_BUCKET_NAME` | Variable | The `bucket_name` output |
| `PREVIEWLET_AWS_REGION` | Variable | The same as `aws_region` in `terraform.tfvars` |
| `PREVIEWLET_DOMAIN` | Variable | The same as `domain` in `terraform.tfvars` |
| `PREVIEWLET_SITE_DIR` | Variable | The folder to upload, from the repo root, e.g. `dist` |

After `terraform apply`, run these from `infra/`, with your own repo and domain:

```sh
REPO=octo-org/my-site
ARN=$(terraform output -json roles | jq -r '."my-site"')
BUCKET=$(terraform output -raw bucket_name)

gh secret set PREVIEWLET_AWS_ROLE_ARN --repo "$REPO" --body "$ARN"
gh variable set PREVIEWLET_BUCKET_NAME --repo "$REPO" --body "$BUCKET"
gh variable set PREVIEWLET_AWS_REGION --repo "$REPO" --body us-east-2
gh variable set PREVIEWLET_DOMAIN --repo "$REPO" --body preview.example.com
gh variable set PREVIEWLET_SITE_DIR --repo "$REPO" --body dist
```

The site folder must contain an `index.html`. If a build creates the folder, add the build steps to `preview.yml` before the folder check.

The workflow comments the preview URL on the pull request, and updates that comment on later pushes.

## Good to know

### Repo names

Each key in `applied_repos` (in `terraform.tfvars`) should be that repo's short name on GitHub:

```hcl
applied_repos = {
  "my-site" = {
    expiry_days    = 7
    github_subject = "repo:octo-org@1/my-site@2"
  }
}
```

The name becomes part of the preview URL, so it can only use lowercase letters, numbers and dashes, up to 53 characters. If the GitHub name doesn't fit, like `My_Site`, pick one that does and tell the workflow:

```sh
gh variable set PREVIEWLET_NAME --repo octo-org/My_Site --body my-site
```

The deploy role can only write to the folder named after the key. If the workflow uses a different name, the upload fails with "Access Denied".

### Single-page apps

If the site is a single-page app, set `spa = true` for that repo in `applied_repos`. Paths like `/users/42` then load the app's `index.html` instead of giving a 404.

- **A dot means a file.** If the last part of a path has a dot, it's treated as a file, so `/users/jane.doe` gives a 404.
- **Load files from the root.** Use `/assets/app.js`, not `./assets/app.js`, or they won't load on pages like `/users/42`. Vite does this by default.

### Page addresses

On a normal site, `/about` redirects to `/about/`, which loads `about/index.html`.

- **Pages built as `about.html`** only load at `/about.html`, not `/about`.
- **Files without a dot in their name**, like `/LICENSE`, can't be opened, except in `.well-known`.

### AWS accounts that already use GitHub Actions

An AWS account can hold only one login provider for GitHub Actions. If yours already has one, `terraform apply` fails because it already exists. Set this in `terraform.tfvars` to use the existing one:

```hcl
create_github_provider = false
```

- **Check its audience.** The existing provider must allow `sts.amazonaws.com`, or the workflow can't log in to AWS.
- **Don't switch to `false` later.** If previewlet created the provider, Terraform would delete it, and every project that uses it would lose access.

### Which pull requests get a preview

Pull requests from forks and from Dependabot get no preview, because GitHub doesn't give them the repo's secrets.

Every other pull request gets one, unless it only changes files that `preview.yml` ignores. Those are the `paths` lines that start with `!`:

```yaml
paths:
  - '**'
  - '!README.md'
  - '!.github/**'
  - '.github/workflows/preview.yml'
```

- **Ignore only files the site never uses.** An extra preview is harmless, but a missing one is easy to overlook. If the site is built from Markdown, don't ignore `**/*.md`.
- **Order matters.** The last matching line wins, so `preview.yml` still counts even though the rest of `.github` is ignored.
- **Undoing the changes can skip the cleanup.** If a pull request ends up changing only ignored files, its preview stays up until it expires.
- **Don't make the preview job a required check.** When it's skipped, GitHub waits for it forever and blocks the merge.

### How uploads work

Each run uploads in two steps:

1. `aws s3 cp --recursive` re-uploads every file, even unchanged ones. This restarts the expiry clock on each file.
2. `aws s3 sync --delete` removes files in that PR's folder that are no longer in the new build.
