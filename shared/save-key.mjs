import { randomUUID } from 'node:crypto';
import { mkdirSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { defaultDirs } from './apply-config.mjs';

export function cleanKey(text) {
  const key = text.trim();
  if (!/^sk-[A-Za-z0-9_-]+$/.test(key)) throw new Error('Expected an EasyCLIProxyAPI client key that starts with sk-.');
  return key;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    const key = cleanKey(readFileSync(0, 'utf8'));
    const { ompDir } = defaultDirs();
    mkdirSync(ompDir, { recursive: true, mode: 0o700 });
    const temp = join(ompDir, `.ecpa-${randomUUID()}.key`);
    try {
      writeFileSync(temp, `${key}\n`, { flag: 'wx', mode: 0o600 });
      renameSync(temp, join(ompDir, 'ecpa.key'));
    } finally { rmSync(temp, { force: true }); }
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
