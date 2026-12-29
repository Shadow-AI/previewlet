// Run from infra/: node --test tests/*.test.js
const { test } = require('node:test');
const assert = require('node:assert');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');

const workflow = readFileSync(join(__dirname, '../../.github/workflows/preview.yml'), 'utf8');

test('preview workflow actions use full commit SHAs', () => {
    const refs = [...workflow.matchAll(/^\s*uses:\s*([^\s#]+)/gm)].map((match) => match[1]);

    assert.ok(refs.length > 0);
    for (const ref of refs) {
        assert.match(ref, /^[^@\s]+@[0-9a-f]{40}$/, `${ref} must be pinned to a commit SHA`);
    }
});
