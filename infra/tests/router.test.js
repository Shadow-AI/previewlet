// Run from infra/: node --test tests/router.test.js
const { test } = require('node:test');
const assert = require('node:assert');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');

// Put SPA_REPOS above the router, as Terraform does in cdn.tf.
const router = readFileSync(join(__dirname, '../functions/router.js'), 'utf8');
const handler = new Function(`const SPA_REPOS = ["app"];\n${router}\nreturn handler;`)();

// [hostname before the domain, path, expected S3 path or status code]
const cases = [
    // Normal site
    ['pr-1-site', '/', '/site/pr-1/index.html'],
    ['pr-1-site', '/style.css', '/site/pr-1/style.css'],
    ['pr-1-site', '/a/b/app.js', '/site/pr-1/a/b/app.js'],
    ['pr-1-site', '/about/', '/site/pr-1/about/index.html'],
    ['pr-1-site', '/users/42', '/site/pr-1/users/42'],

    // Repo names with dashes
    ['pr-42-my-site', '/', '/my-site/pr-42/index.html'],
    ['pr-7-site-v2', '/x.png', '/site-v2/pr-7/x.png'],

    // Single-page app: pages go to index.html, files don't
    ['pr-9-app', '/', '/app/pr-9/index.html'],
    ['pr-9-app', '/users/42', '/app/pr-9/index.html'],
    ['pr-9-app', '/users/42/', '/app/pr-9/index.html'],
    ['pr-9-app', '/v1.2/users', '/app/pr-9/index.html'],
    ['pr-9-app', '/app.js', '/app/pr-9/app.js'],
    ['pr-9-app', '/assets/a.b.css', '/app/pr-9/assets/a.b.css'],
    ['pr-9-app', '/missing.js', '/app/pr-9/missing.js'],
    ['pr-9-app', '/users/jane.doe', '/app/pr-9/users/jane.doe'],
    ['pr-1-site', '/index%2ehtml', '/site/pr-1/index%2ehtml'],

    // Only an exact repo name counts as an SPA
    ['pr-9-app-two', '/users/42', '/app-two/pr-9/users/42'],

    // Hidden files and folders are not served
    ['pr-1-site', '/.git/HEAD', 404],
    ['pr-1-site', '/.git/config', 404],
    ['pr-1-site', '/.env', 404],
    ['pr-1-site', '/assets/.env', 404],
    ['pr-9-app', '/.env', 404],
    ['pr-1-site', '/.well-known/.env', 404],
    ['pr-1-site', '/%2eenv', 404],
    ['pr-1-site', '/assets%2f.env', 404],
    ['pr-1-site', '/%2egit/HEAD', 404],
    ['pr-1-site', '/.well-known/%2eenv', 404],
    ['pr-1-site', '/%zz', 404],

    // .well-known is the one hidden folder that stays public
    ['pr-1-site', '/.well-known/acme-challenge/token', '/site/pr-1/.well-known/acme-challenge/token'],

    // Not a preview hostname
    ['hello', '/', 404],
    ['hello', '/users/42', 404],
    ['pr-x-site', '/', 404],
    ['pr-1', '/', 404],
    ['xpr-1-site', '/', 404],
];

for (const [name, uri, expected] of cases) {
    test(`${name} ${uri} -> ${expected}`, () => {
        const host = { value: `${name}.preview.example.com` };
        const result = handler({ request: { uri, headers: { host } } });
        assert.strictEqual(result.statusCode ?? result.uri, expected);
    });
}
