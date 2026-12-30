// Run from infra/: node --test tests/*.test.js
const { test } = require('node:test');
const assert = require('node:assert');
const { mkdtempSync, readFileSync, rmSync, writeFileSync } = require('node:fs');
const { spawnSync } = require('node:child_process');
const { tmpdir } = require('node:os');
const { join } = require('node:path');

const action = readFileSync(join(__dirname, '../../action.yml'), 'utf8');

test('uploads skip hidden files', () => {
    const filters = '--exclude ".*" --exclude "*/.*" --include ".well-known/*" --exclude ".well-known/.*" --exclude ".well-known/*/.*"';
    assert.ok(action.includes(`FILTERS=(${filters})`));

    const commands = action.split('\n').filter((line) => line.includes('aws s3 cp ') || line.includes('aws s3 sync '));
    assert.strictEqual(commands.length, 2);
    for (const command of commands) {
        assert.ok(command.includes('"${FILTERS[@]}"'), command);
    }
});

// The script of the action's first step, which decides the folder and URL.
const planScript = action
    .split('- name: decide what to do')[1]
    .split('      run: |\n')[1]
    .split('\n    - name:')[0]
    .replace(/^ {8}/gm, '');

const KEY = 'a-made-up-key-that-is-long-enough-for-tests';

function plan(env) {
    const dir = mkdtempSync(join(tmpdir(), 'previewlet-'));
    try {
        writeFileSync(join(dir, 'index.html'), '');
        writeFileSync(join(dir, 'output'), '');
        const { status, stdout } = spawnSync('bash', ['-eo', 'pipefail', '-c', planScript], {
            encoding: 'utf8',
            env: {
                PATH: process.env.PATH,
                GITHUB_EVENT_NAME: 'pull_request',
                GITHUB_REPOSITORY: 'octo-org/my-site',
                GITHUB_ACTOR: 'octocat',
                GITHUB_OUTPUT: join(dir, 'output'),
                HEAD_REPO: 'octo-org/my-site',
                ACTION: 'synchronize',
                PR: '24',
                ROLE_ARN: 'role',
                BUCKET: 'bucket',
                DOMAIN: 'preview.example.com',
                REGION: 'us-east-2',
                SITE_DIR: dir,
                NAME: 'my-site',
                URL_KEY: 'off',
                ...env,
            },
        });
        const lines = readFileSync(join(dir, 'output'), 'utf8').trim().split('\n').filter(Boolean);
        return { status, stdout, ...Object.fromEntries(lines.map((line) => line.split(/=(.*)/s))) };
    } finally {
        rmSync(dir, { recursive: true });
    }
}

test('without a key, URLs stay the same', () => {
    const result = plan({});
    assert.strictEqual(result.url, 'https://pr-24-my-site.preview.example.com');
    assert.strictEqual(result.dst, 's3://bucket/my-site/pr-24/');
    assert.strictEqual(result.old, undefined);
});

test('with a key, the URL and folder get the same code', () => {
    const result = plan({ URL_KEY: KEY });
    const code = result.url.match(/^https:\/\/pr-24--([a-z0-9]{10})-my-site\.preview\.example\.com$/)[1];
    assert.strictEqual(result.dst, `s3://bucket/my-site/pr-24--${code}/`);
    assert.strictEqual(result.old, 's3://bucket/my-site/pr-24/');
});

test('closing finds the same folders as uploading', () => {
    const upload = plan({ URL_KEY: KEY });
    const cleanup = plan({ URL_KEY: KEY, ACTION: 'closed' });
    assert.strictEqual(cleanup.mode, 'cleanup');
    assert.strictEqual(cleanup.dst, upload.dst);
    assert.strictEqual(cleanup.old, upload.old);
});

test('the code depends on the key, the repo and the pull request', () => {
    const code = (env) => plan({ URL_KEY: KEY, ...env }).dst.match(/--(.{10})\/$/)[1];
    const codes = [code({}), code({ PR: '25' }), code({ NAME: 'my-docs' }), code({ URL_KEY: `${KEY}-2` })];
    assert.strictEqual(new Set(codes).size, 4);
});

test('a missing or short key stops the run', () => {
    for (const [key, message] of [['', /url-key input is empty/], ['short', /too short/]]) {
        const result = plan({ URL_KEY: key });
        assert.strictEqual(result.status, 1);
        assert.match(result.stdout, message);
        assert.strictEqual(result.url, undefined);
    }
});

test('a URL that would be too long stops the run', () => {
    const name = 'a'.repeat(50);
    assert.strictEqual(plan({ NAME: name }).status, 0);
    const result = plan({ NAME: name, URL_KEY: KEY });
    assert.strictEqual(result.status, 1);
    assert.match(result.stdout, /a URL allows 63/);
});

test('forks are skipped before the key is checked', () => {
    assert.strictEqual(plan({ HEAD_REPO: 'someone/my-site', URL_KEY: '' }).mode, 'skip');
});

test('the router finds the folder the action uploads to', () => {
    const router = readFileSync(join(__dirname, '../functions/router.js'), 'utf8');
    const handler = new Function(`const SPA_REPOS = [];\n${router}\nreturn handler;`)();
    for (const env of [{}, { URL_KEY: KEY }]) {
        const { url, dst } = plan(env);
        const request = handler({ request: { uri: '/', headers: { host: { value: new URL(url).host } } } });
        assert.strictEqual(`s3://bucket${request.uri}`, `${dst}index.html`);
    }
});
