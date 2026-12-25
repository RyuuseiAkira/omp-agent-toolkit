import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync, statSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';
import { cleanKey } from '../shared/save-key.mjs';

test('spaces and line breaks around the key are removed', () => {
  assert.equal(cleanKey('  sk-abc_123\r\n'), 'sk-abc_123');
});

test('invalid inputs are refused without repeating them', () => {
  for (const wrong of ['', 'sk-', 'hunter2', 'sk-a b', 'http://127.0.0.1:8317']) {
    assert.throws(() => cleanKey(wrong), e => /starts with sk-/.test(e.message) && (wrong.length < 4 || !e.message.includes(wrong)));
  }
});

test('stdin is saved privately and a rejected replacement leaves the key alone', t => {
  const dir = mkdtempSync(join(tmpdir(), 'agent-key-'));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  const cli = fileURLToPath(new URL('../shared/save-key.mjs', import.meta.url));
  const run = input => spawnSync(process.execPath, [cli], { env: { ...process.env, PI_CODING_AGENT_DIR: dir }, input, encoding: 'utf8' });
  assert.equal(run(' sk-test_key\r\n').status, 0);
  assert.equal(run('not-a-key').status, 1);
  const file = join(dir, 'ecpa.key');
  assert.equal(readFileSync(file, 'utf8'), 'sk-test_key\n');
  if (process.platform !== 'win32') assert.equal(statSync(file).mode & 0o777, 0o600);
});
