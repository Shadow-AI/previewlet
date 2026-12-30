# Quickstart

> [!TIP]
> **Using an agent?** Install the [setup skill](../skills/previewlet-setup/SKILL.md), and it will do these steps with you, asking before each change. For Claude Code:
>
> ```sh
> mkdir -p ~/.claude/skills/previewlet-setup
> curl -fsSL https://raw.githubusercontent.com/Shadow-AI/previewlet/main/skills/previewlet-setup/SKILL.md -o ~/.claude/skills/previewlet-setup/SKILL.md
> ```
>
> Then ask it to "set up previewlet". For other agents, give them the link to the skill.

**You need:**

- ☁️ An AWS account, and a login for it that can create S3, CloudFront, ACM and IAM resources
- 🏗️ [Terraform](https://developer.hashicorp.com/terraform/install) 1.10 or later
- 🌐 A domain whose DNS records you can edit

**Optional:** the commands below also use `aws`, `gh` and `jq`, but previewlet doesn't need them. Without them, create the state bucket in the [AWS console](guide.md#the-state-file), get `github_subject` from the [GitHub API](https://docs.github.com/en/rest/actions/oidc), read the role ARN from `terraform output -json roles`, and add the settings on GitHub under **Settings → Secrets and variables → Actions**.

Steps 1 to 3 set up AWS, once. Steps 4 and 5 are for each repo.

## 📝 1. Write your Terraform file

> [!TIP]
> Make a new **private** repo just for this setup, such as `previewlet-aws`. [Why a separate repo?](guide.md#where-to-keep-your-terraform)

Add this `.gitignore`:

```
.terraform/
*.tfstate*
```

And this `main.tf`:

```hcl
terraform {
  backend "s3" {
    bucket       = "my-terraform-state"
    key          = "previewlet/terraform.tfstate"
    region       = "us-east-2"
    use_lockfile = true
  }
}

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

Change the state bucket's name, both regions, the domain and the repos to your own. Bucket names are shared by everyone on AWS, so pick one nobody else will have. To get a repo's `github_subject`, run:

```sh
gh api repos/octo-org/my-site/actions/oidc/customization/sub --jq .sub_claim_prefix
```

**Just trying it out?** Leave out the `terraform` block, and skip the state bucket in step 2. Terraform then keeps its [state](guide.md#the-state-file) in this folder.

If the AWS account already lets GitHub Actions log in, [change one setting](guide.md#aws-accounts-that-already-use-github-actions) first.

## 🔒 2. Create the state bucket and certificate

First, check your AWS login. This should show the account you want to use:

```sh
aws sts get-caller-identity
```

If it fails or shows the wrong account, choose a profile with `export AWS_PROFILE=my-profile`, or [log in another way](https://registry.terraform.io/providers/hashicorp/aws/latest/docs#authentication-and-configuration).

Next, create the bucket for Terraform's state, with the name and region from your `backend` block:

```sh
aws s3 mb s3://my-terraform-state --region us-east-2
aws s3api put-bucket-versioning --bucket my-terraform-state --versioning-configuration Status=Enabled
```

Then create the certificate:

```sh
terraform init
terraform apply -target=module.previewlet.aws_acm_certificate.custom_domain
```

Terraform warns that `-target` isn't for routine use. That's fine here.

The `acm_domain_validations` output has one DNS record. Add it, and keep it for as long as you use previewlet:

| Field | Value |
|---|---|
| Type | `CNAME` |
| Host | `resource_record_name`, without your domain: `_abc123.preview` |
| Value | `resource_record_value` |

> [!IMPORTANT]
> Many DNS providers add your domain to the host for you. If you paste the full name, you can end up with `_abc123.preview.example.com.example.com`, and the next step waits until it times out. After saving, check that your domain appears only once.

To check the record, run this with your full `resource_record_name`. It should print the value:

```sh
dig +short CNAME _abc123.preview.example.com
```

More in the [DNS tips](guide.md#domain-and-dns).

## 🚀 3. Create everything else

```sh
terraform apply
```

This waits until AWS sees the record from step 2, which can take up to 30 minutes, and then a few more for CloudFront. When it's done, add a second CNAME record:

| Field | Value |
|---|---|
| Type | `CNAME` |
| Host | `*.preview`, so it covers `*.preview.example.com` |
| Value | The `cloudfront_domain` output |

✅ **Check it:** open `https://pr-1-test.preview.example.com`. "Preview not found" means it's working, because there's no preview there yet.

Commit `main.tf`, `.gitignore` and `.terraform.lock.hcl` to your private repo.

## 🔑 4. Add the settings to your repos

Change the first three lines, then run this from the folder with your `main.tf`. It sets up every repo in `applied_repos`:

```sh
OWNER=octo-org
REGION=us-east-2
DOMAIN=preview.example.com

BUCKET=$(terraform output -raw bucket_name)
for NAME in $(terraform output -json roles | jq -r 'keys[]'); do
  ARN=$(terraform output -json roles | jq -r --arg name "$NAME" '.[$name]')
  gh secret set PREVIEWLET_AWS_ROLE_ARN --repo "$OWNER/$NAME" --body "$ARN"
  gh variable set PREVIEWLET_BUCKET_NAME --repo "$OWNER/$NAME" --body "$BUCKET"
  gh variable set PREVIEWLET_AWS_REGION --repo "$OWNER/$NAME" --body "$REGION"
  gh variable set PREVIEWLET_DOMAIN --repo "$OWNER/$NAME" --body "$DOMAIN"
done
```

This expects each name in `applied_repos` to match the repo's name on GitHub, and one owner for all of them. For a repo that doesn't fit, or one with a [nickname](guide.md#hide-the-repos-name), set its four values by hand.

## ⚙️ 5. Add the workflow to your repo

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
          # name: my-site # only if the key in applied_repos isn't the repo's GitHub name
```

🎉 **Open a pull request with this file.** When the workflow finishes, it comments the preview URL.

**Private repo?** You can make its preview URLs [hard to guess](guide.md#hard-to-guess-urls), and [hide the repo's name](guide.md#hide-the-repos-name).

For everything else, such as single-page apps, costs and removing it, see the [guide](guide.md).
