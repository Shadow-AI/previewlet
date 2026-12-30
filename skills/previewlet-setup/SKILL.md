---
name: previewlet-setup
description: Set up previewlet, which gives each pull request of a static site its own preview URL on the user's AWS account, or add a repo to an existing previewlet setup. Use when the user asks to install, set up or configure previewlet, or to add pull request previews with it.
---

# Set up previewlet

Read the [quickstart](https://github.com/Shadow-AI/previewlet/blob/main/docs/quickstart.md) first and follow it. It has the files and commands. This skill adds what to ask, when to stop, and what to check. For details, see the [guide](https://github.com/Shadow-AI/previewlet/blob/main/docs/guide.md).

Run this on the user's own computer, with their AWS login, while they're there to approve changes. Don't ask them to paste AWS keys into the chat.

## Rules

- Get the user's approval before every `terraform apply`. Run `terraform plan -out=tfplan`, summarise what it adds, changes and destroys, and wait for a yes. Then run `terraform apply tfplan` and delete `tfplan`.
- Stop if a plan destroys or replaces anything the user didn't ask for.
- Never use `-auto-approve`, and never run `terraform destroy`.
- Ask before you create a bucket or a repo, change a repo's settings, push, or open a pull request. One yes can cover several of these if you list them.
- Never commit state files or `tfplan`, and never print the role ARNs or other secrets.
- The user adds the DNS records. Give them the exact values and wait.

## Which job is it?

- No previewlet setup yet: do "Set up AWS", then "Add a repo".
- There's already a `main.tf` with the `previewlet` module: do "Add a repo" only, from that folder.

## Set up AWS

Ask for anything you can't find out yourself:

- The domain for previews, such as `preview.example.com`
- The AWS profile and region
- The name of the private setup repo, and the state bucket
- The repos that need previews

Then follow quickstart steps 1 to 3, with these checks:

1. Before creating anything, run `aws sts get-caller-identity` and have the user confirm it's the right account.
2. Run `aws iam list-open-id-connect-providers`. If `token.actions.githubusercontent.com` is listed, set `create_github_provider = false`.
3. Apply the certificate first, with `-target`. Give the user the DNS record as type, host and value. Leave their domain off the host, and tell them why: many DNS providers add it for them.
4. Run `dig +short CNAME` on the full record name. Don't start the full apply until it prints the right value.
5. The full apply can take over 30 minutes. Run it so that it won't be cut off, and tell the user it will be slow.
6. Give the user the second DNS record, then open `https://pr-1-test.<domain>`. "Preview not found" means it works.

## Add a repo

Ask how the site is built, which folder the build creates, and whether it's a single-page app. Check the repo first, because it often has the answers. If the repo is private, also ask whether they want [hard-to-guess URLs](https://github.com/Shadow-AI/previewlet/blob/main/docs/guide.md#hard-to-guess-urls) or a [nickname](https://github.com/Shadow-AI/previewlet/blob/main/docs/guide.md#hide-the-repos-name) in place of the repo's name.

1. Add the repo to `applied_repos`. Get its `github_subject` with the quickstart's command. Set `spa = true` for a single-page app.
2. Plan and apply. Each new repo should add 2 things, change the expiry rules, and destroy nothing. The rules can look like an existing repo is being renamed, which is [harmless](https://github.com/Shadow-AI/previewlet/blob/main/docs/guide.md#terraform-module). For a single-page app, the router changes too. If the plan shows no changes, the repo is already applied, so go on to its settings.
3. Compare the repo's settings with the Terraform outputs, because they may still point to an old setup. A secret's value can't be read, so replace the role ARN if you're not sure of it. Set the values for this repo only, using the four `gh` lines inside the loop in quickstart step 4. The full loop rewrites the settings of every repo in `applied_repos`, so only use it when they all need it. If the key is a nickname, use the guide's commands, which set the real repo.
4. If the repo has no previewlet workflow yet, add `.github/workflows/preview.yml` from quickstart step 5, on a new branch, with the repo's real build and `site-dir`. If the key isn't the GitHub name, add the `name` input too.
5. For hard-to-guess URLs, follow the guide's steps. Check that `ref` in `main.tf` is `v1.1.0` or later and applied before you add `url-key`. Run `gh secret list` first, and don't replace a `PREVIEWLET_URL_KEY` that's already there, because that changes the URLs of open pull requests. Pipe the key straight into `gh secret set`, so it's never shown.
6. Open a pull request, or re-run the preview on one that's already open. Wait for the workflow, and open the URL it comments.

Don't merge the pull request. Give the user the preview URL and let them decide.

## If something fails

| Problem | Likely cause |
|---|---|
| `No valid credential sources found` | This terminal has no AWS login. Set `AWS_PROFILE`, or ask the user to log in |
| 403 on the state bucket | The wrong AWS account, or the login can't use that bucket. A profile must be set in both the `backend` and `provider` blocks |
| The full apply waits on the certificate | The DNS record is wrong. Check for a doubled domain, like `preview.example.com.example.com` |
| The GitHub login provider already exists | Set `create_github_provider = false`, but only if previewlet didn't create it |
| The workflow can't assume the role | The `github_subject` is wrong, or the repo's settings are missing or out of date |
| "The url-key input is empty" | The repo has no `PREVIEWLET_URL_KEY` secret, or the workflow uses a different name |
| A URL with a code shows "Preview not found" | The AWS setup is older than `v1.1.0`. Update it and apply |
| The upload gives `Access Denied` | The workflow's name for the repo doesn't match its key in `applied_repos` |

If a fix isn't clear, stop and show the user the error. Don't delete or recreate AWS resources to get past it.
