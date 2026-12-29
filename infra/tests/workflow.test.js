// Run from infra/: node --test tests/*.test.js
const { test } = require('node:test');
const assert = require('node:assert');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');

const workflow = readFileSync(join(__dirname, '../../.github/workflows/preview.yml'), 'utf8');

test('uploads exclude .git', () => {
    const commands = workflow.split('\n').filter((line) => line.includes('aws s3 cp ') || line.includes('aws s3 sync '));

    assert.strictEqual(commands.length, 2);
    for (const command of commands) {
        assert.match(command, /--exclude ["']\.git\/\*["']/);
    }
});
