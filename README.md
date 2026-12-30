# previewlet

Gives every pull request its own preview URL, hosted on your own AWS account with S3 and CloudFront. It works with static sites: anything that builds to a folder of files.

```
Pull request 42 in my-site
  → GitHub Actions builds the site
  → uploads it to a private S3 bucket, in my-site/pr-42/
  → CloudFront serves it at https://pr-42-my-site.preview.example.com
  → closing the pull request deletes it
```

**New here?** Start with the [quickstart](#quickstart). For settings and details, see the [guide](docs/guide.md).

> **Previews are public, even for private repos.** Anyone who has or guesses the URL can open one. Search engines are asked not to list them, but don't put anything in a preview that you wouldn't publish.

## What it does

- **A live URL for every pull request**, commented on the pull request and updated on every push.
- **Cleans up after itself.** Closing a pull request deletes its preview, and old ones expire if that's ever missed.
- **Works with any static site**, such as plain HTML, Vite, Astro, or a Next.js static export ([with one setting](docs/guide.md#page-addresses)).
- **Supports [single-page apps](docs/guide.md#single-page-apps)**, so paths like `/users/42` load the app.
- **One AWS setup for all your repos**, and each repo can only change its own previews.
- **No servers, and no AWS keys stored in GitHub.** You pay AWS only for storage and traffic, and small sites should fit [CloudFront's free allowance](docs/guide.md#costs).
- **Nothing to clone.** AWS is set up by a Terraform module, and each repo uses a GitHub Action.

## What it doesn't do

- **Run a server.** Server-rendered pages, API routes and databases won't work. A preview can still call an API that's hosted somewhere else, if that API allows it.
- **Keep previews private.** There's no password or login.
- **Preview pull requests from forks or Dependabot.** GitHub doesn't give them the secrets they'd need.
- **Host your real site.** Previews are temporary, and aren't cached for speed.

## Why I built it

I often want to build several versions of the same thing, look at them side by side, and keep improving the best one. For example, to compare three mocks of a page, I open a pull request for each and get three live URLs:

```
https://pr-12-my-site.preview.example.com   mock A
https://pr-13-my-site.preview.example.com   mock B
https://pr-14-my-site.preview.example.com   mock C
```

They all stay up at the same time, and each one updates when I push to it. When I've picked one, I merge it and close the others, and their previews are deleted.

## Quickstart

You need:

- An AWS account, and the `aws` CLI signed in to it with permission to create S3, CloudFront, ACM and IAM resources
- [Terraform](https://developer.hashicorp.com/terraform/install) 1.10 or later, plus `gh` and `jq`
- A domain whose DNS records you can edit

Steps 1 to 3 set up AWS, once. Steps 4 and 5 are for each repo.

### 1. Write your Terraform file

Make a new folder, anywhere you like, with this `main.tf`:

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

Change the region, the domain and the repos to your own. To get a repo's `github_subject`, run:

```sh
gh api repos/octo-org/my-site/actions/oidc/customization/sub --jq .sub_claim_prefix
```

If the AWS account already lets GitHub Actions log in, [change one setting](docs/guide.md#aws-accounts-that-already-use-github-actions) first.

### 2. Create the certificate

```sh
terraform init
terraform apply -target=module.previewlet.aws_acm_certificate.custom_domain
```

Terraform warns that `-target` isn't for routine use. That's fine here.

Add a CNAME record to your DNS from the `acm_domain_validations` output, and keep it for as long as you use previewlet. If the record doesn't work, see the [DNS tips](docs/guide.md#domain-and-dns).

| Record | Value |
|---|---|
| `resource_record_name` | `resource_record_value` |

### 3. Create everything else

```sh
terraform apply
```

This waits until AWS sees the record from step 2. When it's done, add a second CNAME record:

| Record | Value |
|---|---|
| `*.preview.example.com` | The `cloudfront_domain` output |

To check it, open `https://test.preview.example.com`. A 404 means it's working, because there's no preview there yet.

**Back up `terraform.tfstate`, and don't commit it.** Without it, Terraform can't [update or remove](docs/guide.md#the-state-file) your setup.

### 4. Add the settings to your repo

Run these from the folder with your `main.tf`, with your own repo, region and domain:

```sh
REPO=octo-org/my-site
ARN=$(terraform output -json roles | jq -r '."my-site"')
BUCKET=$(terraform output -raw bucket_name)

gh secret set PREVIEWLET_AWS_ROLE_ARN --repo "$REPO" --body "$ARN"
gh variable set PREVIEWLET_BUCKET_NAME --repo "$REPO" --body "$BUCKET"
gh variable set PREVIEWLET_AWS_REGION --repo "$REPO" --body us-east-2
gh variable set PREVIEWLET_DOMAIN --repo "$REPO" --body preview.example.com
```

### 5. Add the workflow to your repo

Save this as `.github/workflows/preview.yml`. Change the build, and set `site-dir` to the folder it creates:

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

Open a pull request with this file. When the workflow finishes, it comments the preview URL.

## More

The [guide](docs/guide.md) covers everything else:

- [All the settings](docs/guide.md#settings)
- [Single-page apps](docs/guide.md#single-page-apps)
- [Which pull requests get a preview](docs/guide.md#which-pull-requests-get-a-preview)
- [Costs](docs/guide.md#costs)
- [Updating](docs/guide.md#updating) and [removing](docs/guide.md#removing-things) it

## License

[MIT](LICENSE)
