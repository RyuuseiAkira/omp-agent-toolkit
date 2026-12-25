import { isUtf8 } from 'node:buffer';
import { randomUUID } from 'node:crypto';
import { constants, copyFileSync, mkdirSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { isDeepStrictEqual } from 'node:util';

function read(path) {
  try {
    const bytes = readFileSync(path);
    if (!isUtf8(bytes)) throw new Error('expected UTF-8; convert the file before setup');
    return bytes.toString('utf8');
  } catch (error) { if (error.code !== 'ENOENT') throw error; }
}

const template = path => readFileSync(new URL(path, import.meta.url), 'utf8').replace(/\r\n/g, '\n');

export function defaultDirs() {
  const home = homedir();
  const config = process.platform === 'win32' ? process.env.APPDATA : process.env.XDG_CONFIG_HOME;
  return {
    ompDir: resolve(process.env.PI_CODING_AGENT_DIR || join(home, '.omp', 'agent')),
    cavemanDir: join(home, '.caveman'),
    ponytailDir: join(config || join(home, '.config'), 'ponytail'),
  };
}

function rules(old = '') {
  const block = template('omp/RULES.md').trimEnd();
  const start = '<!-- agent-dotfiles:start -->';
  const end = '<!-- agent-dotfiles:end -->';
  const first = old.indexOf(start);
  const last = old.indexOf(end);
  const nl = old.includes('\r\n') ? '\r\n' : '\n';
  const content = block.replaceAll('\n', nl);
  if (first === -1 && last === -1) return `${old}${old ? (old.endsWith(nl) ? nl : nl + nl) : ''}${content}${nl}`;
  if (first === -1 || last < first || old.indexOf(start, first + start.length) !== -1 || old.indexOf(end, last + end.length) !== -1) {
    throw new Error('ambiguous agent-dotfiles markers');
  }
  return old.slice(0, first) + content + old.slice(last + end.length);
}

function models(old, ompDir) {
  const key = resolve(ompDir, 'ecpa.key');
  const shellKey = `'${key.replaceAll('\\', '/').replaceAll("'", "'\\''")}'`;
  const provider = template('omp/models.yml').replace(/"!cat [^\r\n]+"/, () => JSON.stringify(`!cat ${shellKey}`));
  if (!old?.trim()) return provider;
  // ponytail: only patch the standard OMP block layout; refuse unsupported layouts rather than reserializing user YAML.
  const nl = old.includes('\r\n') ? '\r\n' : '\n';
  const lines = old.split(/\r?\n/);
  const root = lines.findIndex(line => /^providers:[ \t]*(?:#.*)?$/.test(line));
  if (root < 0) throw new Error('expected a top-level providers: block');
  let end = root + 1;
  while (end < lines.length && !/^[^\s#]/.test(lines[end])) end++;
  const first = lines.slice(root + 1, end).find(line => !/^\s*(?:#|$)/.test(line));
  if (first !== undefined && !/^ {2}\S/.test(first)) throw new Error('expected provider keys indented by two spaces');
  const start = lines.findIndex((line, i) => i > root && i < end && /^  (?:ecpa|"ecpa"|'ecpa')\s*:/.test(line));
  let next = start + 1;
  if (start >= 0) {
    for (let i = next; i < end; i++) {
      if (/^ {3,}\S/.test(lines[i])) next = i + 1;
      else if (/^ {1,2}[^\s#]/.test(lines[i])) break;
    }
  }
  lines.splice(start >= 0 ? start : root + 1, start >= 0 ? next - start : 0, ...provider.trimEnd().split('\n').slice(1));
  return lines.join(nl);
}

function object(value) {
  if (!value || typeof value !== 'object' || Array.isArray(value)) throw new Error('expected a JSON object');
  return value;
}

function editJson(old, edit) {
  const before = object(old === undefined ? {} : JSON.parse(old));
  const after = structuredClone(before);
  edit(after);
  return old !== undefined && isDeepStrictEqual(before, after) ? old : `${JSON.stringify(after, null, 2)}\n`;
}

function write({ path, old, content }) {
  mkdirSync(dirname(path), { recursive: true });
  if (old !== undefined) {
    try { copyFileSync(path, `${path}.agent-dotfiles.bak`, constants.COPYFILE_EXCL); }
    catch (error) { if (error.code !== 'EEXIST') throw error; }
  }
  const temp = `${path}.${randomUUID()}.tmp`;
  try {
    writeFileSync(temp, content, { flag: 'wx', mode: 0o600 });
    renameSync(temp, path);
  } finally { rmSync(temp, { force: true }); }
}

export function applyConfig({ ompDir, cavemanDir, ponytailDir, dryRun = false }) {
  const changes = [];
  function manage(path, transform) {
    try {
      const old = read(path);
      const content = transform(old);
      if (old !== content) changes.push({ path, old, content });
    } catch (error) { throw new Error(`${path}: ${error.message}`, { cause: error }); }
  }
  manage(join(ompDir, 'RULES.md'), rules);
  manage(join(ompDir, 'extensions', 'caveman-retrieve.ts'), () => template('omp/extensions/caveman-retrieve.ts'));
  manage(join(ompDir, 'models.yml'), old => models(old, ompDir));
  manage(join(ompDir, 'mcp.json'), old => editJson(old, config => {
    const source = JSON.parse(template('omp/mcp.json'));
    config.$schema ??= source.$schema;
    const servers = object(config.mcpServers ??= {});
    Object.assign(object(servers.codegraph ??= {}), source.mcpServers.codegraph);
  }));
  manage(join(cavemanDir, 'caveman.yaml'), () => template('caveman/caveman.yaml'));
  manage(join(ponytailDir, 'config.json'), old => editJson(old, config => { config.defaultMode = 'lite'; }));
  if (!dryRun) for (const change of changes) write(change);
  return changes.map(({ path }) => path);
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    const dryRun = process.argv.includes('--check');
    const paths = applyConfig({ ...defaultDirs(), dryRun });
    for (const path of paths) console.log(path);
    if (dryRun && paths.length) process.exitCode = 1;
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
