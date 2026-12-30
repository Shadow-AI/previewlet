# Contributing

For a small fix, open a pull request. For a bigger change, open an issue first, so I can say whether it fits.

## Run the tests

You need Terraform 1.10 or later and Node. The tests use a fake AWS, so you don't need an account.

```sh
cd infra
terraform init -backend=false
terraform fmt -check -recursive
terraform test
node --test tests/*.test.js
```

## Good to know

- **The router runs on CloudFront, which supports less JavaScript than Node.** For example, a `for...of` loop passes in Node but stops the whole router from loading. I test router changes on CloudFront before releasing them.
- **Pull requests from forks don't get a preview**, because GitHub doesn't give them the secrets.
- **I approve the checks by hand on a first pull request**, so they may take a while to start.
