import assert from 'node:assert/strict';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { applyConfig } from '../shared/apply-config.mjs';

function machine(t, seed = {}) {
  const root = mkdtempSync(join(tmpdir(), 'agent-dots-'));
  t.after(() => rmSync(root, { recursive: true, force: true }));
  const dirs = { ompDir: join(root, 'omp'), cavemanDir: join(root, 'cave'), ponytailDir: join(root, 'pony') };
  const path = name => join(dirs.ompDir, name);
  mkdirSync(dirs.ompDir);
  for (const [name, text] of Object.entries(seed)) writeFileSync(path(name), text);
  return { dirs, path, read: name => readFileSync(path(name), 'utf8'), write: (name, text) => writeFileSync(path(name), text) };
}

const old = 'providers:\r\n  9router:\r\n    baseUrl: http://localhost:20128/v1\r\n';

test('setup converges without rewriting formatted MCP settings', t => {
  const m = machine(t);
  applyConfig(m.dirs);
  assert.ok(existsSync(m.path('extensions/caveman-retrieve.ts')));
  const mcp = JSON.stringify(JSON.parse(m.read('mcp.json')));
  m.write('mcp.json', mcp);
  assert.deepEqual(applyConfig(m.dirs), []);
  assert.equal(m.read('mcp.json'), mcp);
  assert.equal(JSON.parse(readFileSync(join(m.dirs.ponytailDir, 'config.json'), 'utf8')).defaultMode, 'lite');
});

test('dry run reports changes without writing files or creating directories', t => {
  const m = machine(t);
  assert.ok(applyConfig({ ...m.dirs, dryRun: true }).includes(m.path('models.yml')));
  assert.equal(existsSync(m.path('models.yml')), false);
  assert.equal(existsSync(m.dirs.cavemanDir), false);
});

test('setup preserves old providers, disabled CodeGraph, and the first backup', t => {
  const m = machine(t, { 'models.yml': old, 'mcp.json': '{"mcpServers":{"mine":{"command":"x"},"codegraph":{"command":"old","enabled":false}}}' });
  applyConfig(m.dirs);
  assert.match(m.read('models.yml'), /^  ecpa:\r?$/m);
  assert.match(m.read('models.yml'), /^  9router:\r?$/m);
  const { mine, codegraph } = JSON.parse(m.read('mcp.json')).mcpServers;
  assert.equal(mine.command, 'x');
  assert.equal(codegraph.command, 'codegraph');
  assert.equal(codegraph.enabled, false);
  m.write('models.yml', 'providers:\n  other:\n    baseUrl: http://localhost:20000\n');
  applyConfig(m.dirs);
  assert.equal(m.read('models.yml.agent-dotfiles.bak'), old);
});

test('setup replaces managed rules without losing text on either side', t => {
  const m = machine(t, { 'RULES.md': '# Mine\n' });
  applyConfig(m.dirs);
  m.write('RULES.md', m.read('RULES.md').replace('An exact string: grep.', 'stale') + '\nAlso mine\n');
  applyConfig(m.dirs);
  const text = m.read('RULES.md');
  assert.match(text, /^# Mine/);
  assert.match(text, /Also mine/);
  assert.match(text, /An exact string: grep\./);
  assert.equal(text.match(/agent-dotfiles:start/g).length, 1);
});

test('malformed mcp.json is named before setup writes anything', t => {
  const m = machine(t, { 'models.yml': old, 'mcp.json': '{ nope' });
  assert.throws(() => applyConfig(m.dirs), /mcp\.json/);
  assert.equal(m.read('models.yml'), old);
  assert.equal(existsSync(m.path('RULES.md')), false);
  assert.equal(existsSync(m.path('models.yml.agent-dotfiles.bak')), false);
});

test('unsupported provider indentation is refused without hiding existing providers', t => {
  const config = 'providers:\n    9router:\n        baseUrl: http://localhost:20128/v1\n';
  const m = machine(t, { 'models.yml': config });
  assert.throws(() => applyConfig(m.dirs), /models\.yml.*two spaces/);
  assert.equal(m.read('models.yml'), config);
  assert.equal(existsSync(m.path('RULES.md')), false);
});

test('unsupported inline provider map is refused by name', t => {
  const m = machine(t, { 'models.yml': 'providers: {}\n' });
  assert.throws(() => applyConfig(m.dirs), /models\.yml/);
});

test('non-UTF-8 user rules are refused rather than rewritten with replacement characters', t => {
  const m = machine(t, { 'RULES.md': Buffer.from([0x2a, 0xe9]) });
  assert.throws(() => applyConfig(m.dirs), /RULES\.md.*UTF-8/);
  assert.deepEqual(readFileSync(m.path('RULES.md')), Buffer.from([0x2a, 0xe9]));
});
