# previewlet

**A live preview URL for every pull request, on your own AWS account.** For static sites and single-page apps.

[Quickstart](docs/quickstart.md) · [Guide](docs/guide.md)

```
open PR #42 in my-site   →  https://pr-42-my-site.preview.example.com
push to it               →  the preview updates
close it                 →  the preview is deleted
```

> [!WARNING]
> Previews are public, even for private repos. Don't put anything in one that you wouldn't publish.

## Why

I often want to build several versions of the same thing and compare them live. Three mocks, three pull requests, three URLs open side by side. I merge the best one and close the rest.

## Features

| | |
|---|---|
| 🔗 **Automatic** | The URL is commented on the pull request |
| 🧹 **Cleans up** | Previews are deleted on close, and expire if that's missed |
| 📦 **Any static site** | HTML, Vite, Astro, [Next.js export](docs/guide.md#page-addresses), [single-page apps](docs/guide.md#single-page-apps) |
| 🗂️ **Many repos, one setup** | Each repo can only change its own previews |
| 🔑 **No stored AWS keys** | GitHub gets a short-lived login for each run |
| 🎲 **Hard-to-guess URLs** | [Optional](docs/guide.md#hard-to-guess-urls), for private repos |
| 💸 **No servers** | Small sites should fit [CloudFront's free allowance](docs/guide.md#costs) |
| 🤖 **Good with agents** | They only need GitHub, [not AWS](docs/guide.md#using-it-with-agents) |

**Not supported:** server-rendered pages, API routes, databases, password protection, and pull requests from forks or Dependabot.

## How it works

1. **A Terraform module** sets up a private S3 bucket and CloudFront, once.
2. **A GitHub Action** uploads each pull request's build:

```yaml
- uses: Shadow-AI/previewlet@v1
  with:
    role-arn: ${{ secrets.PREVIEWLET_AWS_ROLE_ARN }}
    bucket: ${{ vars.PREVIEWLET_BUCKET_NAME }}
    domain: ${{ vars.PREVIEWLET_DOMAIN }}
    region: ${{ vars.PREVIEWLET_AWS_REGION }}
    site-dir: dist
```

**[Set it up →](docs/quickstart.md)**

🤖 **Have an agent?** Point it at the [setup skill](skills/previewlet-setup/SKILL.md), and it will walk you through it.

## License

[MIT](LICENSE)
