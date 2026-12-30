// Run from infra/: node --test tests/*.test.js
const { test } = require('node:test');
const assert = require('node:assert');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');

const action = readFileSync(join(__dirname, '../../action.yml'), 'utf8');

test('uploads exclude .git', () => {
    const commands = action.split('\n').filter((line) => line.includes('aws s3 cp ') || line.includes('aws s3 sync '));

    assert.strictEqual(commands.length, 2);
    for (const command of commands) {
        assert.match(command, /--exclude ["']\.git\/\*["']/);
    }
});
