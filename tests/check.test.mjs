import assert from 'node:assert/strict';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { applyConfig } from '../shared/apply-config.mjs';
import { runChecks } from '../shared/check.mjs';

async function fixture(t, { gateway = 200, caveman = 200, key = true, chainCount = 1, gatewayStartupMs = 0 } = {}) {
  const root = mkdtempSync(join(tmpdir(), 'agent-check-'));
  t.after(() => rmSync(root, { recursive: true, force: true }));
  const dirs = { ompDir: join(root, 'omp'), cavemanDir: join(root, 'cave'), ponytailDir: join(root, 'pony') };
  applyConfig(dirs);
  if (key) writeFileSync(join(dirs.ompDir, 'ecpa.key'), 'sk-test');
  const start = async fn => {
    const server = createServer(fn);
    await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
    const url = `http://127.0.0.1:${server.address().port}`;
    t.after(() => server.close());
    return { url, server };
  };
  const direct = await start((req, res) => {
    assert.equal(req.url, '/v1/models');
    assert.equal(req.headers.authorization, 'Bearer sk-test');
    res.writeHead(typeof gateway === 'function' ? gateway() : gateway).end('{"data":[{"id":"m"}]}');
  });
  const proxy = await start((req, res) => {
    if (req.url === '/health/live') return res.end('ok');
    assert.equal(req.url, '/compat/ecpa/v1/models');
    assert.equal(req.headers.authorization, 'Bearer sk-test');
    res.end(JSON.stringify({ data: Array.from({ length: chainCount }, (_, i) => ({ id: `m${i}` })) }));
  });
  if (!gateway) await new Promise(resolve => direct.server.close(resolve));
  if (!caveman) await new Promise(resolve => proxy.server.close(resolve));
  return Object.fromEntries((await runChecks({ ecpaUrl: direct.url, cavemanUrl: proxy.url, dirs, which: () => true, gatewayStartupMs })).map(entry => [entry.name, entry]));
}

test('healthy gateway and proxy checks accept real HTTP responses', async t => {
  const checks = await fixture(t);
  for (const name of ['gateway', 'caveman', 'chain', 'config']) assert.equal(checks[name].ok, true, checks[name].fix);
});

test('down Caveman is distinguished from a healthy gateway', async t => {
  const checks = await fixture(t, { caveman: 0 });
  assert.equal(checks.gateway.ok, true);
  assert.equal(checks.caveman.ok, false);
  assert.match(checks.caveman.fix, /8788/);
});

test('down gateway names EasyCLIProxyAPI', async t => {
  const checks = await fixture(t, { gateway: 0 });
  assert.equal(checks.gateway.ok, false);
  assert.match(checks.gateway.fix, /EasyCLIProxyAPI/);
});

test('update waits for a gateway returning a transient startup failure', async t => {
  let attempts = 0;
  const checks = await fixture(t, { gateway: () => ++attempts === 1 ? 503 : 200, gatewayStartupMs: 2000 });
  assert.equal(checks.gateway.ok, true, checks.gateway.fix);
  assert.equal(checks.chain.ok, true, checks.chain.fix);
});

test('HTTP 401 points to the saved key rather than restart advice', async t => {
  const checks = await fixture(t, { gateway: 401 });
  assert.equal(checks.gateway.ok, false);
  assert.match(checks.gateway.fix, /ecpa\.key/);
});

test('missing key points to setup and does not send a model request', async t => {
  const checks = await fixture(t, { key: false });
  assert.equal(checks.key.ok, false);
  assert.match(checks.key.fix, /setup/);
});

test('a proxy with a different model count is not healthy', async t => {
  const checks = await fixture(t, { chainCount: 2 });
  assert.equal(checks.chain.ok, false);
  assert.match(checks.chain.fix, /model count/);
});
