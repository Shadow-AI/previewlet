# previewlet

Gives every pull request its own preview URL, hosted on your own AWS account with S3 and CloudFront. It works with static sites: anything that builds to a folder of files.

```
Pull request 42 in my-site
  → GitHub Actions builds the site
  → uploads it to a private S3 bucket, in my-site/pr-42/
  → CloudFront serves it at https://pr-42-my-site.preview.example.com
  → closing the pull request deletes it
```

**New here?** Start with the [quickstart](docs/quickstart.md). For settings and details, see the [guide](docs/guide.md).

> **Previews are public, even for private repos.** Anyone who has or guesses the URL can open one. Search engines are asked not to list them, but don't put anything in a preview that you wouldn't publish.

## What it does

- **A live URL for every pull request**, commented on the pull request and updated on every push.
- **Cleans up after itself.** Closing a pull request deletes its preview, and old ones expire if that's ever missed.
- **Works with any static site**, such as plain HTML, Vite, Astro, or a Next.js static export ([with one setting](docs/guide.md#page-addresses)).
- **Supports [single-page apps](docs/guide.md#single-page-apps)**, so paths like `/users/42` load the app.
- **One AWS setup for all your repos**, and each repo can only change its own previews.
- **Works well with coding agents.** Each agent opens its own pull request and gets its own URL, with [no AWS access](docs/guide.md#using-it-with-agents).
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

## How you use it

Once AWS is set up, each repo's workflow builds the site and then calls the action:

```yaml
- uses: Shadow-AI/previewlet@v1
  with:
    role-arn: ${{ secrets.PREVIEWLET_AWS_ROLE_ARN }}
    bucket: ${{ vars.PREVIEWLET_BUCKET_NAME }}
    domain: ${{ vars.PREVIEWLET_DOMAIN }}
    region: ${{ vars.PREVIEWLET_AWS_REGION }}
    site-dir: dist
```

- **[Quickstart](docs/quickstart.md):** set up AWS once, then add your first repo.
- **[Guide](docs/guide.md):** all the settings, single-page apps, costs, updating and removing.

## License

[MIT](LICENSE)
