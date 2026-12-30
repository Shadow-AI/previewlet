# Guide

The details behind previewlet. To set it up, start with the [quickstart](quickstart.md).

## Settings

### Terraform module

These go in the `previewlet` module in your `main.tf`:

| Setting | Default | What it does |
|---|---|---|
| `domain` | Required | The domain previews live under, e.g. `preview.example.com` |
| `applied_repos` | Required | The repos that get previews. See below |
| `create_github_provider` | `true` | Set it to `false` if the account [already uses GitHub Actions](#aws-accounts-that-already-use-github-actions) |

Each repo in `applied_repos` has:

| Setting | Default | What it does |
|---|---|---|
| `github_subject` | Required | Tells AWS which repo to trust. The quickstart has the command to get it |
| `expiry_days` | `3` | How long files stay after their last upload, if the pull request is never closed |
| `spa` | `false` | Set it to `true` for a [single-page app](#single-page-apps) |

To add a repo later, add it here and run `terraform apply` again.

For each new repo, the plan should add 2 things (a role and its policy), change the expiry rules, and destroy nothing. The change can look like Terraform is renaming a repo you already have:

```
~ id = "my-site" -> "a-new-site"
```

It isn't. Terraform sorts the repos alphabetically and compares the rules by position, so a new name can push the others down the list. The existing repo's rule shows up as added further down the plan. For a single-page app, the router changes too.

The tags in the quickstart's `provider` block make these resources easy to find in AWS, and in your bill if you turn them on as cost allocation tags.

### GitHub Action

| Input | What it does |
|---|---|
| `role-arn` | The repo's ARN in the `roles` output |
| `bucket` | The `bucket_name` output |
| `domain` | The same as `domain` in your `main.tf` |
| `region` | The region in your `main.tf` |
| `site-dir` | The folder to upload, from the repo root. It must contain an `index.html` |
| `name` | Optional. The repo's key in `applied_repos`, if it differs from the [GitHub name](#repo-names) |
| `url-key` | Optional. A secret that makes preview URLs [hard to guess](#hard-to-guess-urls) |
| `github-token` | Optional. The token used to comment. The default is the workflow's own |

- Everything in `site-dir` becomes public, except [hidden files](#hidden-files).
- Keep `closed` in the workflow's `types`. That run deletes the preview.
- To use the preview URL in later steps, give the previewlet step an `id`, such as `preview`, and read `steps.preview.outputs.url`.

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

With [hard-to-guess URLs](#hard-to-guess-urls), keep the name to 41 characters, because the code takes up some of the space.

The deploy role can only write to the folder named after the key. If the workflow uses a different name, the upload fails with "Access Denied".

## Domain and DNS

- You need two CNAME records. One proves to AWS that you own the domain, and AWS uses it again to renew the certificate. The other sends every preview address to CloudFront.
- On Cloudflare, set both records to "DNS only".
- Many DNS providers add your domain to the end of the record name for you. If yours does, leave that part out.
- Previews can set cookies for the whole domain they're on. If your real site has logins, use a separate domain for previews.
- The certificate comes first because a full `terraform apply` waits for its DNS record, but doesn't show you the record until it's finished.

## How previews behave

### Who can see them

Anyone who has or guesses the URL can open a preview, even if the repo is private. Search engines are asked not to list them. Previews are also temporary and not cached for speed, so don't use one to host a real site.

### Hard-to-guess URLs

Preview URLs normally follow a pattern, so someone who knows one can guess the others. If your repo is private, you can add a code to each URL:

```
https://pr-24-my-site.preview.example.com               without a key
https://pr-24--k7x2m9qa4t-my-site.preview.example.com   with a key
```

This isn't a password. Anyone with the link can still open the preview, and the URL still shows the repo's name, unless you [use a nickname](#hide-the-repos-name). It doesn't help on a public repo, where anyone can read the URL in the pull request's comment.

To turn it on:

1. [Update your AWS setup](#updating) to `v1.1.0` or later. On an older version, URLs with a code show "Preview not found".
2. Give the repo a random key. You don't need to keep a copy:

   ```sh
   openssl rand -hex 32 | gh secret set PREVIEWLET_URL_KEY --repo octo-org/my-site
   ```

3. Add it to the previewlet step in `preview.yml`:

   ```yaml
   url-key: ${{ secrets.PREVIEWLET_URL_KEY }}
   ```

The action works out the code from the key, the repo's name and the pull request's number, so a pull request keeps the same URL each time you push.

- Pull requests that are already open switch over the next time their preview runs, and the old copy is deleted. Until then, the old URL still works. To switch one without a push, close and reopen it.
- If you change or remove the key, open pull requests get new URLs the same way. Copies at the old URLs with a code stay up until they expire.

### Hide the repo's name

Preview URLs include the repo's name, so sharing one tells people what a private repo is called. You can use a nickname instead:

```
https://pr-24-my-site.preview.example.com    the repo's name
https://pr-24-blue-fox.preview.example.com   a nickname
```

This only changes the URL. The page itself may still name the project, and the pull request's number can still be guessed unless you also use [a key](#hard-to-guess-urls).

1. In your `main.tf`, use the nickname as the key in `applied_repos`, then run `terraform apply`. It follows the same rules as any other [repo name](#repo-names). Keep `github_subject` as it is, because that's how AWS knows the real repo:

   ```hcl
   "blue-fox" = {
     expiry_days    = 7
     github_subject = "repo:octo-org@1/my-site@2"
   }
   ```

2. Add the settings to the real repo. The quickstart's loop can't do this, because it looks for a repo called `blue-fox`. Change the first four lines, then run this from the folder with your `main.tf`:

   ```sh
   NAME=blue-fox
   REPO=octo-org/my-site
   REGION=us-east-2
   DOMAIN=preview.example.com

   gh secret set PREVIEWLET_AWS_ROLE_ARN --repo "$REPO" --body "$(terraform output -json roles | jq -r --arg name "$NAME" '.[$name]')"
   gh variable set PREVIEWLET_BUCKET_NAME --repo "$REPO" --body "$(terraform output -raw bucket_name)"
   gh variable set PREVIEWLET_AWS_REGION --repo "$REPO" --body "$REGION"
   gh variable set PREVIEWLET_DOMAIN --repo "$REPO" --body "$DOMAIN"
   ```

3. Add the nickname to the previewlet step in `preview.yml`:

   ```yaml
   name: blue-fox
   ```

If the repo already has previews, close its open pull requests before you start. Changing the key replaces the repo's AWS role and removes the old name's expiry rule, so anything left under the old name [stays public](#remove-a-repo) until you delete it. Reopen the pull requests once all three steps are done.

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

- Ignore only files the site never uses. An extra preview is harmless, but a missing one is easy to overlook. If the site is built from Markdown, don't ignore `**/*.md`.
- The last matching line wins, so `preview.yml` still counts even though the rest of `.github` is ignored.
- If a pull request ends up changing only ignored files, its preview stays up until it expires.
- Don't make the preview job a required check. When it's skipped, GitHub waits for it forever and blocks the merge.

### Single-page apps

If the site is a single-page app, set `spa = true` for that repo in `applied_repos`. Paths like `/users/42` then load the app's `index.html` instead of giving a 404.

- If the last part of a path has a dot, it's treated as a file, so `/users/jane.doe` gives a 404.
- Load files from the root. Use `/assets/app.js`, not `./assets/app.js`, or they won't load on pages like `/users/42`. Vite does this by default.

### Page addresses

On a normal site, `/about` redirects to `/about/`, which loads `about/index.html`.

- Pages built as `about.html` only load at `/about.html`, not `/about`. Next.js static exports do this by default, so set `trailingSlash: true` in `next.config.js`.
- Files without a dot in their name, like `/LICENSE`, can't be opened, except in `.well-known`.

### Hidden files

Files and folders that start with a dot, like `.git` and `.env`, are never uploaded, at any depth. The router also gives a 404 for them. The one exception is `.well-known` at the top of the site folder, which is meant to be public.

### How uploads work

Each run uploads in two steps:

1. `aws s3 cp --recursive` re-uploads every file, even unchanged ones. This restarts the expiry clock on each file.
2. `aws s3 sync --delete` removes files in that PR's folder that are no longer in the new build.

## Using it with agents

There are two ways to use an agent, and they need different access.

### Setting up previewlet

An agent can do the setup with the [setup skill](../skills/previewlet-setup/SKILL.md). Run it on your own computer, where it uses your AWS login, and approve each change yourself. Any agent can read the file. The [quickstart](quickstart.md) shows how to install it for Claude Code.

### Building sites

Several agents can each build a version on their own branch, and you compare the live URLs. GitHub Actions does the building and uploading, so these agents never need AWS credentials or Terraform.

Give the agent:

- A GitHub token for that one repo, with write access to contents and pull requests only
- Network access to `github.com` and `api.github.com`, plus your preview domain if it should check its own work

Keep for yourself:

- AWS credentials, Terraform and its state file. You need them for setup, to change settings, and to add or remove repos
- Permission to change workflows, secrets and repo settings
- Merging

What to know first:

- An agent can publish. Anything it puts in the site folder goes on a public URL, even from a private repo. Don't use previews in repos where that would be a problem.
- Your sandbox's network rules don't cover GitHub Actions. The build runs on GitHub's machines, and an agent can change what the build does.
- The damage is limited, because the repo's AWS role can only change that repo's own previews.

## Running it

### Costs

There's nothing to pay per hour, only for what you use. CloudFront's [always-free allowance](https://aws.amazon.com/cloudfront/getting-started/) covers 1 TB and 10 million requests a month, plus 2 million function runs. Each request runs the router function once, so you'd reach that last limit first. S3 charges a small amount for storage and uploads.

Heavy traffic to a preview could cost you money, so set up a [budget alert](https://docs.aws.amazon.com/cost-management/latest/userguide/budgets-managing-costs.html).

### Where to keep your Terraform

Keep it in its own private repo. The repos that get previews only need their settings and a workflow:

```mermaid
flowchart TB
  setup["<b>previewlet-aws</b> (private)<br/>main.tf"]
  sites["<b>Your site repos</b><br/>preview.yml"]
  subgraph aws["AWS"]
    direction LR
    roles["A role for each repo"] --> bucket["Previews bucket"] --> cdn["CloudFront"]
  end
  setup -->|terraform apply| aws
  sites -->|upload previews| aws
```

- One setup serves every repo, so it doesn't belong inside any one of them.
- Someone who works on `my-site` can get previews without being able to change AWS.
- Commit `.terraform.lock.hcl`, which keeps the AWS provider on the same version everywhere.
- Run `terraform apply` yourself. Running it from GitHub Actions means giving a workflow wide access to your AWS account.

If you name an AWS profile in the file instead of using `AWS_PROFILE`, add `profile = "my-profile"` to both the `backend` and `provider` blocks. They log in separately.

### The state file

Terraform records what it created in a state file. Without it, Terraform can't update or remove your setup. The quickstart keeps it in an S3 bucket, so it isn't tied to one computer, and `use_lockfile` stops two applies from running at once.

The state bucket should:

- Be separate from the previews bucket, which is served publicly and deleted by `terraform destroy`
- Have versioning on, so you can go back to an earlier state
- Block all public access, which is the default for new buckets
- Use the default encryption, SSE-S3

Your AWS login needs `s3:ListBucket` on the bucket, and `s3:GetObject`, `s3:PutObject` and `s3:DeleteObject` on the files in it. If `terraform init` gives a 403 error, check these, and that you're logged in to the right account.

To move a state file from your computer to S3, create the bucket, add the `backend` block from the [quickstart](quickstart.md) to your `main.tf`, then run:

```sh
terraform init -migrate-state
terraform plan
```

Answer `yes` to copy the state. The plan should show no changes. If it wants to create everything again, don't apply it, because the state wasn't copied.

If you keep the state on your computer, back up `terraform.tfstate`. Never commit it, even to a private repo: it can contain sensitive values, and an old copy can make Terraform undo or repeat changes.

### Updating

Change `ref` in your `main.tf` to the new version, then run:

```sh
terraform init -upgrade
terraform apply
```

The action updates by itself if you use `@v1`, but the AWS setup only changes when you apply it.

To hear about new versions, let Dependabot open a pull request for each one. Add this to your setup repo as `.github/dependabot.yml`:

```yaml
version: 2
updates:
  - package-ecosystem: terraform
    directory: /
    schedule:
      interval: weekly
```

After merging one, run the two commands above. Keep `ref` on a full version like `v1.0.0`, not `v1`, so your AWS setup never changes by surprise.

### AWS accounts that already use GitHub Actions

An AWS account can hold only one login provider for GitHub Actions. If yours already has one, `terraform apply` fails because it already exists. Add this to the `previewlet` module in your `main.tf` to use the existing one:

```hcl
create_github_provider = false
```

- The existing provider must allow `sts.amazonaws.com`, or the workflow can't log in to AWS.
- Don't switch to `false` later. If previewlet created the provider, Terraform would delete it, and every project that uses it would lose access.

## Removing things

### Remove a repo

Close its open pull requests first, so their previews are deleted. Then remove it from `applied_repos` and run `terraform apply`.

This also removes the repo's expiry rule and deploy role.

> [!WARNING]
> Any previews still in the bucket stay public and never expire.

To delete them yourself, run this from the folder with your `main.tf`:

```sh
aws s3 rm "s3://$(terraform output -raw bucket_name)/my-site/" --recursive
```

### Remove everything

If other projects log in to AWS from GitHub Actions, check first whether they use the login provider previewlet created. This deletes it.

Close every open pull request that has a preview, or a new push could upload files again while you're removing things. AWS won't delete a bucket that still has files in it, so empty it next.

> [!CAUTION]
> This deletes every preview.

```sh
aws s3 rm "s3://$(terraform output -raw bucket_name)" --recursive
terraform destroy
```

Then delete the two DNS records, and the workflow and `PREVIEWLET_` settings in each repo. Terraform doesn't manage the state bucket, so if nothing else uses it, delete it by hand last.
