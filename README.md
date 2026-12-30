# previewlet

Gives every pull request its own preview URL, hosted on your own AWS account with S3 and CloudFront. It works with static sites: anything that builds to a folder of files.

```
Pull request 42 in my-site
  → GitHub Actions builds the site
  → uploads it to a private S3 bucket, in my-site/pr-42/
  → CloudFront serves it at https://pr-42-my-site.preview.example.com
  → closing the pull request deletes it
```

There are no servers to run, and one setup serves all your repos.

> **Previews are public, even for private repos.** Anyone who has or guesses the URL can open one. Search engines are asked not to list them, but don't put anything in a preview that you wouldn't publish.

## AWS setup

Do this once.

### 1. Get ready

You need:

- An AWS account, and the `aws` CLI signed in to it with permission to create S3, CloudFront, ACM and IAM resources
- [Terraform](https://developer.hashicorp.com/terraform/install) 1.10 or later, plus `gh` and `jq`
- A domain whose DNS records you can edit

Previews can set cookies for the whole domain they're on. If your real site has logins, use a separate domain for previews.

### 2. Write your Terraform file

You don't need a copy of this repo. Make a new folder, anywhere you like, with this `main.tf`:

```hcl
provider "aws" {
  region = "us-east-2"

  default_tags {
    tags = {
      Project   = "previewlet"
      ManagedBy = "terraform"
    }
  }
}

module "previewlet" {
  source = "github.com/Shadow-AI/previewlet//infra?ref=v1.0.0"

  domain = "preview.example.com"
  applied_repos = {
    "my-site" = {
      expiry_days    = 7
      github_subject = "repo:octo-org@1/my-site@2"
    }
  }
}

output "acm_domain_validations" {
  value = module.previewlet.acm_domain_validations
}

output "cloudfront_domain" {
  value = module.previewlet.cloudfront_domain
}

output "bucket_name" {
  value = module.previewlet.bucket_name
}

output "roles" {
  value     = module.previewlet.roles
  sensitive = true
}
```

Change the region, the domain and the repos to your own. The tags make these resources easy to find in AWS, and in your bill if you turn them on as cost allocation tags. To get a repo's `github_subject`, run:

```sh
gh api repos/octo-org/my-site/actions/oidc/customization/sub --jq .sub_claim_prefix
```

`expiry_days` is how long files stay after their last upload, if the pull request is never closed. It's 3 if you leave it out.

### 3. Create the certificate

Do this on its own first. A full `terraform apply` waits for the certificate's DNS record, but doesn't show you the record until it's finished.

```sh
terraform init
terraform apply -target=module.previewlet.aws_acm_certificate.custom_domain
```

Terraform warns that `-target` isn't for routine use. That's fine here.

Add a CNAME record to your DNS from the `acm_domain_validations` output:

| Record | Value |
|---|---|
| `resource_record_name` | `resource_record_value` |

Keep this record. AWS also uses it to renew the certificate.

### 4. Create everything else

```sh
terraform apply
```

Then add a second CNAME record, so every preview address goes to CloudFront:

| Record | Value |
|---|---|
| `*.preview.example.com` | The `cloudfront_domain` output |

If your DNS is on Cloudflare, set both records to "DNS only".

To check it, open `https://test.preview.example.com`. A 404 means it's working, because there's no preview there yet.

### Keep the state file safe

Terraform records what it created in `terraform.tfstate`, on your computer. Without it, Terraform can't update or remove your setup. Back it up, and don't commit it, because it can contain sensitive values. If the folder is in a git repo, add this to its `.gitignore`:

```
.terraform/
*.tfstate*
```

### Updating it later

Change `ref` to the new version, then run:

```sh
terraform init -upgrade
terraform apply
```

The action updates by itself if you use `@v1`, but this part only changes when you apply it.

## GitHub repo setup

### 1. Add the settings

The repo must be in `applied_repos` in your `main.tf`. If you add it later, run `terraform apply` again.

Each repo that gets previews needs four values:

| Name | Type | Value |
|---|---|---|
| `PREVIEWLET_AWS_ROLE_ARN` | Secret | That repo's ARN in the `roles` output |
| `PREVIEWLET_BUCKET_NAME` | Variable | The `bucket_name` output |
| `PREVIEWLET_AWS_REGION` | Variable | The region in your `main.tf` |
| `PREVIEWLET_DOMAIN` | Variable | The domain in your `main.tf` |

After `terraform apply`, run these from the folder with your `main.tf`, with your own repo, region and domain:

```sh
REPO=octo-org/my-site
ARN=$(terraform output -json roles | jq -r '."my-site"')
BUCKET=$(terraform output -raw bucket_name)

gh secret set PREVIEWLET_AWS_ROLE_ARN --repo "$REPO" --body "$ARN"
gh variable set PREVIEWLET_BUCKET_NAME --repo "$REPO" --body "$BUCKET"
gh variable set PREVIEWLET_AWS_REGION --repo "$REPO" --body us-east-2
gh variable set PREVIEWLET_DOMAIN --repo "$REPO" --body preview.example.com
```

### 2. Add the workflow

Save this as `.github/workflows/preview.yml` in that repo:

```yaml
name: Preview

on:
  pull_request:
    types: [opened, closed, synchronize, reopened]

permissions:
  id-token: write # log in to AWS
  contents: read
  pull-requests: write # comment the preview URL

concurrency:
  group: preview-${{ github.event.pull_request.number }}
  cancel-in-progress: true

jobs:
  preview:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v7

      # Replace this with your own build, or delete it if there isn't one.
      - name: build
        if: github.event.action != 'closed'
        run: |
          npm ci
          npm run build

      - uses: Shadow-AI/previewlet@v1
        with:
          role-arn: ${{ secrets.PREVIEWLET_AWS_ROLE_ARN }}
          bucket: ${{ vars.PREVIEWLET_BUCKET_NAME }}
          domain: ${{ vars.PREVIEWLET_DOMAIN }}
          region: ${{ vars.PREVIEWLET_AWS_REGION }}
          site-dir: dist
```

- **`site-dir`** is the folder to upload, from the repo root. It must contain an `index.html`, and **everything in it becomes public**, except [hidden files](#hidden-files).
- **Keep `closed` in `types`.** That run deletes the preview.
- **The preview URL** is commented on the pull request, and later pushes update the same comment. Later steps can also use it: give the previewlet step an `id`, such as `preview`, and read `steps.preview.outputs.url`.

## Good to know

### Repo names

Each key in `applied_repos` should be that repo's short name on GitHub:

```hcl
applied_repos = {
  "my-site" = {
    expiry_days    = 7
    github_subject = "repo:octo-org@1/my-site@2"
  }
}
```

The name becomes part of the preview URL, so it can only use lowercase letters, numbers and dashes, up to 53 characters. If the GitHub name doesn't fit, like `My_Site`, pick one that does and add it to the previewlet step in `preview.yml`:

```yaml
name: my-site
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

An AWS account can hold only one login provider for GitHub Actions. If yours already has one, `terraform apply` fails because it already exists. Add this to the `previewlet` module in your `main.tf` to use the existing one:

```hcl
create_github_provider = false
```

- **Check its audience.** The existing provider must allow `sts.amazonaws.com`, or the workflow can't log in to AWS.
- **Don't switch to `false` later.** If previewlet created the provider, Terraform would delete it, and every project that uses it would lose access.

### Which pull requests get a preview

Pull requests from forks and from Dependabot get no preview, because GitHub doesn't give them the repo's secrets.

Every other pull request gets one. To skip those that only change files the site doesn't use, add `paths` under `pull_request` in `preview.yml`. Lines that start with `!` are ignored:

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

### Hidden files

Files and folders that start with a dot, like `.git` and `.env`, are never uploaded, at any depth. The router also gives a 404 for them. The one exception is `.well-known` at the top of the site folder, which is meant to be public.

### How uploads work

Each run uploads in two steps:

1. `aws s3 cp --recursive` re-uploads every file, even unchanged ones. This restarts the expiry clock on each file.
2. `aws s3 sync --delete` removes files in that PR's folder that are no longer in the new build.

### Costs

There's nothing to pay per hour, only for what you use. CloudFront's [always-free allowance](https://aws.amazon.com/cloudfront/getting-started/) covers 1 TB and 10 million requests a month, plus 2 million function runs. Each request runs the router function once, so you'd reach that last limit first. S3 charges a small amount for storage and uploads.

Heavy traffic to a preview could cost you money, so set up a [budget alert](https://docs.aws.amazon.com/cost-management/latest/userguide/budgets-managing-costs.html).

## Removing things

### Remove a repo

Close its open pull requests first, so their previews are deleted. Then remove it from `applied_repos` and run `terraform apply`.

This also removes the repo's expiry rule and deploy role. **Any previews still in the bucket stay public and never expire.** To delete them yourself, run this from the folder with your `main.tf`:

```sh
aws s3 rm "s3://$(terraform output -raw bucket_name)/my-site/" --recursive
```

### Remove everything

If other projects log in to AWS from GitHub Actions, check first whether they use the login provider previewlet created. This deletes it.

Close every open pull request that has a preview, or a new push could upload files again while you're removing things. AWS won't delete a bucket that still has files in it, so empty it next. **This deletes every preview.**

```sh
aws s3 rm "s3://$(terraform output -raw bucket_name)" --recursive
terraform destroy
```

Then delete the two DNS records, and the workflow and `PREVIEWLET_` settings in each repo.
