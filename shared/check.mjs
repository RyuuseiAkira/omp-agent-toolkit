import { accessSync, constants, readFileSync, statSync } from 'node:fs';
import { delimiter, join, resolve } from 'node:path';
import { setTimeout as delay } from 'node:timers/promises';
import { fileURLToPath } from 'node:url';
import { applyConfig, defaultDirs } from './apply-config.mjs';
import { cleanKey } from './save-key.mjs';

const tools = ['omp', 'codegraph', 'semble', 'qmd', 'cass', 'caveman', 'ast-grep'];

function onPath(command) {
  const win = process.platform === 'win32';
  const extensions = win ? (process.env.PATHEXT || '.EXE;.CMD;.BAT').split(';') : [''];
  const directories = (process.env.PATH || '').split(delimiter).filter(Boolean);
  return directories.some(directory => extensions.some(ext => {
    const file = join(directory.replace(/^"|"$/g, ''), command + ext);
    try {
      accessSync(file, win ? constants.F_OK : constants.X_OK);
      return statSync(file).isFile();
    } catch { return false; }
  }));
}

async function models(url, key, timeout = 4000) {
  const response = await fetch(url, { headers: { Authorization: `Bearer ${key}` }, signal: AbortSignal.timeout(timeout), redirect: 'error' });
  if (!response.ok) {
    await response.body?.cancel();
    return { status: response.status, count: 0 };
  }
  const payload = await response.json();
  return { status: response.status, count: Array.isArray(payload?.data) ? payload.data.length : 0 };
}

export async function runChecks({ ecpaUrl = 'http://127.0.0.1:8317', cavemanUrl = 'http://127.0.0.1:8788', dirs = defaultDirs(), which = onPath, gatewayStartupMs = 0 } = {}) {
  const missing = tools.filter(tool => !which(tool));
  const out = [];
  const add = (name, ok, fix) => out.push({ name, ok, fix: ok ? '' : fix });
  add('tools', missing.length === 0, `Missing on PATH: ${missing.join(', ')}. Run the setup script and reopen your terminal.`);
  let key;
  try { key = cleanKey(readFileSync(join(dirs.ompDir, 'ecpa.key'), 'utf8')); } catch { /* reported by the key check */ }
  add('key', Boolean(key), 'Move an invalid ecpa.key aside, then run setup and save the EasyCLIProxyAPI client key.');
  let gateway;
  if (key) {
    const deadline = performance.now() + gatewayStartupMs;
    do {
      const budget = gatewayStartupMs ? Math.max(1, Math.min(4000, Math.ceil(deadline - performance.now()))) : 4000;
      try { gateway = await models(`${ecpaUrl}/v1/models`, key, budget); } catch { gateway = undefined; }
      if (gateway && ![502, 503, 504].includes(gateway.status)) break;
      const remaining = deadline - performance.now();
      if (remaining <= 0) break;
      await delay(Math.min(250, remaining));
    } while (performance.now() < deadline);
  }
  add('gateway', gateway?.status === 200 && gateway.count > 0, !key ? 'Fix the key check first.'
    : [401, 403].includes(gateway?.status) ? 'EasyCLIProxyAPI rejected ecpa.key. Move it aside and rerun setup to save the current client key.'
    : `Start EasyCLIProxyAPI on 8317 and sign in to at least one provider${gateway ? ` (HTTP ${gateway.status}, ${gateway.count} models)` : ''}.`);
  let live = false;
  try {
    const response = await fetch(`${cavemanUrl}/health/live`, { signal: AbortSignal.timeout(4000), redirect: 'error' });
    live = response.status === 200;
    await response.body?.cancel();
  } catch { /* reported by the Caveman check */ }
  add('caveman', live, 'Start Caveman on 8788 using the platform setup guide.');
  let chain;
  if (out[2].ok && live) {
    try { chain = await models(`${cavemanUrl}/compat/ecpa/v1/models`, key); } catch { /* reported by the chain check */ }
  }
  add('chain', chain?.status === 200 && chain.count === gateway.count, !out[2].ok || !live ? 'Fix gateway and caveman first.'
    : 'Caveman did not return the gateway model count. Reapply caveman.yaml and restart Caveman.');
  try {
    const pending = applyConfig({ ...dirs, dryRun: true });
    add('config', pending.length === 0, `Run node shared/apply-config.mjs; pending: ${pending.join(', ')}`);
  } catch (error) { add('config', false, error.message); }
  return out;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  const checks = await runChecks({ gatewayStartupMs: process.argv.includes('--wait-for-gateway') ? 20000 : 0 });
  for (const { name, ok, fix } of checks) console.log(ok ? `OK    ${name}` : `FAIL  ${name}: ${fix}`);
  if (checks.some(check => !check.ok)) process.exitCode = 1;
}
