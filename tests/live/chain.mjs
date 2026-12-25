import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { defaultDirs } from '../../shared/apply-config.mjs';
import { cleanKey } from '../../shared/save-key.mjs';

const model = process.argv[2];
assert.match(model ?? '', /^[a-zA-Z0-9._-]+$/, 'Usage: node tests/live/chain.mjs <model-id>');
const key = cleanKey(readFileSync(join(defaultDirs().ompDir, 'ecpa.key'), 'utf8'));
const recovery = 'mcp__caveman__caveman_retrieve';
const bash = { type: 'function', name: 'bash', description: 'Run a shell command', parameters: { type: 'object', properties: { command: { type: 'string' } }, required: ['command'], additionalProperties: false }, strict: false };
const retrieve = { type: 'function', name: recovery, description: 'Recover original tool output', parameters: { type: 'object', properties: { recovery_handle: { type: 'string' } }, required: ['recovery_handle'], additionalProperties: false }, strict: false };
// ponytail: Fresh content per run; Caveman replays cached rewrites without fresh-compression headers.
const run = randomUUID();
const output = Array.from({ length: 3000 }, (_, i) => i === 1500 ? `ERROR disk full (run ${run})` : `INFO worker ${i} heartbeat ok`).join('\n');

for (const enabled of [true, false]) {
  const response = await fetch('http://127.0.0.1:8788/compat/ecpa/v1/responses', {
    method: 'POST', redirect: 'error', signal: AbortSignal.timeout(90_000),
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${key}` },
    body: JSON.stringify({ model, stream: true, store: false, input: [
      { role: 'user', content: 'Find the error in the log. Reply with one line.' },
      { type: 'function_call', call_id: 'call_log', name: 'bash', arguments: '{"command":"cat fixture.log"}' },
      { type: 'function_call_output', call_id: 'call_log', output },
    ], tools: enabled ? [bash, retrieve] : [bash] }),
  });
  const before = response.headers.get('x-caveman-tokens-before');
  const after = response.headers.get('x-caveman-tokens-after');
  assert.equal(response.status, 200, `${model}: streaming response returned HTTP ${response.status}`);
  const stream = await response.text();
  assert.match(stream, /(?:event: response\.completed|"type"\s*:\s*"response\.completed")/, `${model}: stream did not complete`);
  if (enabled) {
    assert.ok(Number(before) > 0 && Number(after) > 0 && Number(after) < Number(before) / 2,
      `${model}: expected compression to below half, observed ${before} → ${after}`);
    console.log(`${model}: ${before} → ${after} estimated tokens with recovery`);
  } else {
    assert.equal(before, null);
    assert.equal(after, null);
    console.log(`${model}: passed through without recovery`);
  }
}
