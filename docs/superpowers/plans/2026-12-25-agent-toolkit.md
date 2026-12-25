# Agent Toolkit Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Set up OMP with EasyCLIProxyAPI, Caveman Engine, Ponytail Lite, CodeGraph, Semble, ast-grep, QMD and CASS on Windows and NixOS, with update scripts and plain guides.

**Architecture:** Everything both systems share (config files, the config installer, the health check) is plain Node in `shared/`, written and tested once. Each system adds only a thin install script and an update script. NixOS also gets a flake module for packages and services.

**Tech Stack:** Node 22.13+ (built-in test runner, no npm dependencies), PowerShell 7, Bash, Nix flakes with Home Manager, Scoop, uv, GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-25-agent-toolkit-design.md`

## Global Constraints

- Work in `D:\project\agent-dotfiles`. Never edit `akira-dots` or the paseo repo's tracked files.
- Ports: Caveman `127.0.0.1:8788`, EasyCLIProxyAPI `127.0.0.1:8317`, its Linux web UI `127.0.0.1:9317`. Nothing listens on `0.0.0.0`.
- OMP provider name: `ecpa`. Caveman mount name: `ecpa`.
- No secret in the repo. The client key lives only in `~/.omp/agent/ecpa.key`.
- 9router keeps running until Task 9. The current chat depends on it.
- Before changing a file that already exists, copy it once to `<file>.agent-dotfiles.bak`. Never overwrite that backup.
- Every script is safe to run twice.
- `C:` keeps at least 8 GB free.
- Guides: short sentences, no unexplained terms, and after each command, what the reader should see.

## Review Focus

1. Caveman or EasyCLIProxyAPI is not running: the health check names the broken link and its fix, not just "failed". (Task 3)
2. `mcp.json` is not valid JSON: setup stops, names the file, and changes nothing at all. (Task 1)
3. The user added their own text to `RULES.md`: it survives every setup and update run. (Task 1)
4. The key is pasted with spaces or a line break, or the wrong thing is pasted: setup trims it, and refuses anything not starting with `sk-`. (Task 3)
5. An update is started from inside OMP: it refuses, because it would stop the proxy that OMP is using. (Task 7)

## File Structure

| Path | Responsibility |
| --- | --- |
| `shared/omp/RULES.md` | When OMP should use which tool |
| `shared/omp/models.yml` | The `ecpa` provider |
| `shared/omp/mcp.json` | The CodeGraph server |
| `shared/omp/extensions/caveman-retrieve.ts` | Recovery tool that lets Caveman compress |
| `shared/caveman/caveman.yaml` | Caveman proxy settings |
| `shared/apply-config.mjs` | Merges the files above into the user's folders |
| `shared/save-key.mjs` | Cleans and saves the pasted client key |
| `shared/check.mjs` | Health check, same on both systems |
| `windows/setup.ps1`, `windows/update.ps1`, `windows/caveman.vbs` | Windows install, update, autostart |
| `flake.nix`, `linux/home.nix`, `linux/system.nix` | NixOS packages and services |
| `linux/setup.sh`, `linux/update.sh` | Tools that are not in nixpkgs, and updates |
| `tests/` | Node tests, plus one live test that uses a little quota |
| `.github/workflows/check.yml` | Runs the tests and builds the Linux side |
| `README.md`, `docs/*.md` | Guides |

---

### Task 1: Shared config and its installer

**Files:**
- Create: `.gitignore`, `shared/omp/RULES.md`, `shared/omp/models.yml`, `shared/omp/mcp.json`, `shared/caveman/caveman.yaml`, `shared/apply-config.mjs`
- Test: `tests/apply-config.test.mjs`

**Interfaces:**
- Produces: `applyConfig({ ompDir, cavemanDir, ponytailDir, dryRun = false }): string[]`, returning the paths it changed (or would change).
- Produces: `defaultDirs(): { ompDir, cavemanDir, ponytailDir }`. `ompDir` is `$PI_CODING_AGENT_DIR` or `~/.omp/agent`. `cavemanDir` is `~/.caveman`. `ponytailDir` is `%APPDATA%\ponytail` on Windows, otherwise `${XDG_CONFIG_HOME:-~/.config}/ponytail`.
- Produces: command `node shared/apply-config.mjs [--check]`. It prints changed paths. `--check` writes nothing and exits 1 if anything would change.

- [ ] **Step 1: `git init -b main`, then create `.gitignore`** with `*.key`, `*.bak`, `.codegraph/`, `result`, and `.gitattributes` with `* text=auto eol=lf` so both systems compare the same bytes.

- [ ] **Step 2: Create the shared files with exactly this content**

`shared/omp/RULES.md`:

```markdown
<!-- agent-dotfiles:start -->
## Which search tool to use

- How code works, who calls it, or what a change affects: `codegraph_explore`, only when the repo root has a `.codegraph/` folder. In a shell: `codegraph explore "<question>"`.
- Code you can describe but not name, or a repo without `.codegraph/`: `semble search "<description>" <path>`.
- Code by its shape, such as every call to `foo($A)`: the `ast_grep` tool.
- An exact string: grep.
- Markdown notes and docs: `qmd search "<words>" -c <project>`. If the wording is unknown, use `qmd query`, which is slower.
- Past Codex or Claude Code sessions: `cass search "<words>" --mode lexical --no-maintenance --robot --limit 5 --timeout 5000`. Never run `cass` alone; it opens a full-screen app.
- Do not run `codegraph init`, `qmd embed` or `cass index` unless asked.
- Text marked `[caveman: ...]` was shortened. If you need the full text, call `mcp__caveman__caveman_retrieve` with its `ccr_` handle.
<!-- agent-dotfiles:end -->
```

`shared/omp/models.yml`:

```yaml
providers:
  ecpa:
    baseUrl: http://127.0.0.1:8788/compat/ecpa/v1
    apiKey: "!cat ~/.omp/agent/ecpa.key"
    api: openai-responses
    discovery:
      type: openai-models-list
      injectV1: false
    # EasyCLIProxyAPI does not report context sizes, and OMP would guess 1050000 for both.
    modelOverrides:
      gpt-6.2-sol:
        contextWindow: 500000
      gpt-6.3-astra:
        contextWindow: 272000
```

`shared/omp/mcp.json`:

```json
{
  "$schema": "https://raw.githubusercontent.com/can1357/oh-my-pi/main/packages/coding-agent/src/config/mcp-schema.json",
  "mcpServers": {
    "codegraph": { "command": "codegraph", "args": ["serve", "--mcp"] }
  }
}
```

`shared/caveman/caveman.yaml`:

```yaml
label: agent-dotfiles
mode: compress
savings_profile: standard   # "max" also lowers reasoning effort on short follow-ups
listen: 127.0.0.1:8788
compat:
  ecpa:
    base_url: http://127.0.0.1:8317
    api_key_env: ECPA_API_KEY   # not used: OMP sends its own key
```

- [ ] **Step 3: Write the failing tests** in `tests/apply-config.test.mjs`

```js
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, mkdirSync, readFileSync, writeFileSync, existsSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { applyConfig } from '../shared/apply-config.mjs';

function machine(seed = {}) {
  const root = mkdtempSync(join(tmpdir(), 'dots-'));
  const dirs = { ompDir: join(root, 'omp'), cavemanDir: join(root, 'cave'), ponytailDir: join(root, 'pony') };
  mkdirSync(dirs.ompDir);
  for (const [name, text] of Object.entries(seed)) writeFileSync(join(dirs.ompDir, name), text);
  return { dirs, omp: n => join(dirs.ompDir, n), read: n => readFileSync(join(dirs.ompDir, n), 'utf8') };
}
const old9router = 'providers:\n  9router:\n    baseUrl: http://localhost:20128/v1\n';

test('fresh machine gets every file, second run changes nothing', () => {
  const m = machine();
  assert.equal(applyConfig(m.dirs).length, 5); // RULES, models, mcp, caveman, ponytail
  assert.deepEqual(applyConfig(m.dirs), []);
  assert.equal(JSON.parse(readFileSync(join(m.dirs.ponytailDir, 'config.json'), 'utf8')).defaultMode, 'lite');
});

test('dry run reports changes but writes nothing', () => {
  const m = machine();
  assert.equal(applyConfig({ ...m.dirs, dryRun: true }).length, 5);
  assert.equal(existsSync(m.omp('models.yml')), false);
});

test('existing provider and MCP servers are kept, original backed up once', () => {
  const m = machine({ 'models.yml': old9router, 'mcp.json': '{"mcpServers":{"mine":{"command":"x"},"codegraph":{"command":"old","enabled":false}}}' });
  applyConfig(m.dirs);
  assert.match(m.read('models.yml'), /^  ecpa:$/m);
  assert.match(m.read('models.yml'), /^  9router:$/m);
  const { mine, codegraph } = JSON.parse(m.read('mcp.json')).mcpServers;
  assert.equal(mine.command, 'x');
  assert.equal(codegraph.command, 'codegraph');
  assert.equal(codegraph.enabled, false); // a server the user turned off stays off
  writeFileSync(m.omp('models.yml'), 'providers:\n  other:\n    baseUrl: http://x\n');
  applyConfig(m.dirs);
  assert.equal(m.read('models.yml.agent-dotfiles.bak'), old9router);
});

test('text the user added around the rules block survives', () => {
  const m = machine({ 'RULES.md': '# Mine\n' });
  applyConfig(m.dirs);
  writeFileSync(m.omp('RULES.md'), m.read('RULES.md').replace('An exact string: grep.', 'stale') + '\nAlso mine\n');
  applyConfig(m.dirs);
  const text = m.read('RULES.md');
  assert.match(text, /^# Mine/);
  assert.match(text, /Also mine/);
  assert.match(text, /An exact string: grep\./);
  assert.equal(text.match(/agent-dotfiles:start/g).length, 1);
});

test('broken mcp.json stops everything and names the file', () => {
  const m = machine({ 'mcp.json': '{ nope', 'models.yml': old9router });
  assert.throws(() => applyConfig(m.dirs), /mcp\.json/);
  assert.equal(m.read('models.yml'), old9router);
  assert.equal(existsSync(m.omp('RULES.md')), false);
});

test('models.yml without a plain "providers:" line is refused by name', () => {
  const m = machine({ 'models.yml': 'providers: {}\n' });
  assert.throws(() => applyConfig(m.dirs), /models\.yml/);
});
```

- [ ] **Step 4: Run `node --test "tests/*.test.mjs"`.** Expected: FAIL, `Cannot find module ... apply-config.mjs`.

- [ ] **Step 5: Implement `shared/apply-config.mjs`** to the interface above. Work out every new file content first and write only after all of them succeed; that is what makes the broken-file test pass. Rules per file:
  - `RULES.md`: replace the text between the two markers, or append the block.
  - `models.yml`: insert the `ecpa` block right after the line `providers:`; if `  ecpa:` exists, replace that block up to the next line indented two spaces or less.
  - `mcp.json`: set only `command` and `args` of `mcpServers.codegraph`, and `$schema` if it is missing. Count the file as changed only when its parsed values differ, because OMP rewrites its formatting.
  - `caveman.yaml`: replace whole file.
  - Ponytail `config.json`: set only `defaultMode`.

- [ ] **Step 6: Run `node --test "tests/*.test.mjs"`.** Expected: 6 pass.

- [ ] **Step 7: Commit** `feat: shared OMP, Caveman and Ponytail config`

---

### Task 2: Recovery tool for Caveman

**Files:**
- Create: `shared/omp/extensions/caveman-retrieve.ts`
- Modify: `shared/apply-config.mjs` (also copy the extension to `<ompDir>/extensions/`), `tests/apply-config.test.mjs` (both counts of 5 become 6)
- Test: `tests/caveman-retrieve.test.mjs`

**Interfaces:**
- Produces: OMP tool `mcp__caveman__caveman_retrieve({ recovery_handle: string })`. Tasks 4 and 9 rely on this exact name.

- [ ] **Step 1: Write the failing test**

```js
import { test } from 'node:test';
import assert from 'node:assert/strict';
import load from '../shared/omp/extensions/caveman-retrieve.ts';

function loaded(result) {
  let tool; const calls = [];
  const str = { describe: () => str };
  load({
    zod: { object: s => s, string: () => str },
    registerTool: t => { tool = t; },
    exec: async (cmd, args) => { calls.push([cmd, args]); return result; },
  });
  return { tool, calls };
}

test('registers the exact name Caveman looks for, always visible, read-only', () => {
  const { tool } = loaded();
  assert.equal(tool.name, 'mcp__caveman__caveman_retrieve');
  assert.equal(tool.loadMode, 'essential');
  assert.equal(tool.approval, 'read');
});

test('accepts a bare handle or a full marker and returns the original', async () => {
  const { tool, calls } = loaded({ code: 0, stdout: 'full text', stderr: '' });
  const out = await tool.execute('1', { recovery_handle: '<<ccr:ccr_0123abcd>>' });
  assert.equal(out.content[0].text, 'full text');
  assert.deepEqual(calls[0][1], ['retrieve', 'ccr_0123abcd']);
  assert.match(calls[0][0], /caveman-engine(\.exe)?$/);
});

test('bad handle never reaches the command line; engine errors are reported', async () => {
  const bad = loaded({ code: 0, stdout: '', stderr: '' });
  await assert.rejects(bad.tool.execute('1', { recovery_handle: '--help; rm' }), /ccr_/);
  assert.equal(bad.calls.length, 0);
  const gone = loaded({ code: 1, stdout: '', stderr: 'unknown handle' });
  await assert.rejects(gone.tool.execute('1', { recovery_handle: 'ccr_ff' }), /unknown handle/);
});
```

- [ ] **Step 2: Run `node --test "tests/*.test.mjs"`.** Expected: FAIL, module not found.
- [ ] **Step 3: Implement** `export default function cavemanRetrieve(pi)`. Take the handle with `/ccr_[A-Za-z0-9_]+/`. Run `~/.caveman/bin/caveman-engine` (`.exe` on Windows) by full path through `pi.exec`. Use only type syntax Node can strip.
- [ ] **Step 4: Run `node --test "tests/*.test.mjs"`.** Expected: 9 pass.
- [ ] **Step 5: Commit** `feat: let Caveman compress OMP requests safely`

---

### Task 3: Windows setup and health check

**Files:**
- Create: `shared/check.mjs`, `shared/save-key.mjs`, `windows/setup.ps1`, `windows/caveman.vbs`
- Test: `tests/check.test.mjs`, `tests/save-key.test.mjs`

**Interfaces:**
- Consumes: `applyConfig`, `defaultDirs`.
- Produces: `runChecks({ ecpaUrl, cavemanUrl, dirs, which }): Promise<{ name: string, ok: boolean, fix: string }[]>`. `which(command): boolean` is passed in so tests do not depend on installed tools.
- Produces: command `node shared/check.mjs`. One line per check, `OK    <name>` or `FAIL  <name>: <fix>`. Exits 1 if any failed.
- Produces: `cleanKey(text: string): string`, and command `node shared/save-key.mjs`, which reads the key from standard input and writes `<ompDir>/ecpa.key` with mode `0600`. It never prints the key.

- [ ] **Step 1: Write the failing tests** in `tests/check.test.mjs`, using `node:http` servers on random ports:
  - `everything up`: both servers return `{"data":[{"id":"m"}]}`; checks `gateway`, `caveman` and `chain` are `ok`.
  - `Caveman down`: only the gateway server runs; `gateway` is ok, `caveman` fails, and its `fix` contains `8788`.
  - `gateway down`: `gateway` fails, and its `fix` contains `EasyCLIProxyAPI`.
  - `gateway rejects the key`: the server returns 401; the `gateway` fix contains `ecpa.key`.
  - `key missing`: check `key` fails, and its `fix` contains `setup`.

  And in `tests/save-key.test.mjs`:

```js
test('spaces and line breaks around the key are removed', () => {
  assert.equal(cleanKey('  sk-abc_123\r\n'), 'sk-abc_123');
});
test('anything else is refused without repeating it', () => {
  for (const wrong of ['', 'sk-', 'hunter2', 'sk-a b', 'http://127.0.0.1:8317'])
    assert.throws(() => cleanKey(wrong), e => /starts with sk-/.test(e.message) && (wrong.length < 4 || !e.message.includes(wrong)));
});
```

- [ ] **Step 2: Run `node --test "tests/*.test.mjs"`.** Expected: the 7 new tests fail.

- [ ] **Step 3: Implement `shared/save-key.mjs`, and `shared/check.mjs`** with these checks, in this order:

| Name | Passes when |
| --- | --- |
| `tools` | `omp codegraph semble qmd cass caveman ast-grep` are all on PATH; the fix lists the missing ones |
| `key` | `<ompDir>/ecpa.key` starts with `sk-` |
| `gateway` | `GET {ecpaUrl}/v1/models` with the key returns 200 and at least one model |
| `caveman` | `GET {cavemanUrl}/health/live` returns 200 |
| `chain` | `GET {cavemanUrl}/compat/ecpa/v1/models` returns the same model count as `gateway` |
| `config` | `applyConfig({ ...dirs, dryRun: true })` returns `[]` |

- [ ] **Step 4: Run `node --test "tests/*.test.mjs"`.** Expected: 16 pass.

- [ ] **Step 5: Create `windows/caveman.vbs`** (hidden start at sign-in, same method 9router uses today)

```vbs
Set sh = CreateObject("WScript.Shell")
Set env = sh.Environment("Process")
env("CAVE_SSRF_ALLOWLIST") = "127.0.0.1"
env("CAVEMAN_CACHE_WARM") = "off"
sh.Run """" & sh.ExpandEnvironmentStrings("%USERPROFILE%\.caveman\bin\caveman-proxy.exe") & """", 0, False
```

- [ ] **Step 6: Write `windows/setup.ps1`.** Skip anything already installed. Stop at the first failed command and print its name. Order:
  1. Require `scoop`, `git`, `omp`, and `node` 22.13 or newer. If one is missing, print its install command and exit 1.
  2. `scoop bucket add extras`; `scoop bucket add dicklesworthstone https://github.com/Dicklesworthstone/scoop-bucket`. Add each only if `scoop bucket list` does not show it: adding one twice returns exit code 2, which would stop the second run.
  3. `scoop install uv ast-grep extras/easycliproxyapi dicklesworthstone/cass`, each only if missing.
  4. `npm install -g @colbymchenry/codegraph @tobilu/qmd @caveman-ai/cli`, each only if missing.
  5. `uv tool install semble`; `uv tool update-shell`. Also add `~\.local\bin` to this script's own `PATH`, or the check at the end cannot find `semble` on a new PC.
  6. `caveman setup --install`, which downloads the signed program files into `~/.caveman/bin`.
  7. `omp plugin marketplace add DietrichGebert/ponytail`; `omp plugin install ponytail@ponytail`; `omp config set astGrep.enabled true`.
  8. `cass sources agents exclude antigravity --keep-indexed-data`, before any index exists.
  9. `node shared/apply-config.mjs`.
  10. Copy `caveman.vbs` to the Startup folder as `agent-dotfiles-caveman.vbs`, and run it if port 8788 is free.
  11. If `ecpa.key` is missing: open EasyCLIProxyAPI, tell the user to sign in and copy the client key, read it with `Read-Host -MaskInput`, and pipe it to `node shared/save-key.mjs`. Ask again if that refuses it. In a non-interactive shell, print this instruction and continue.
  12. `node shared/check.mjs`.

- [ ] **Step 7: Run it on this PC:** `pwsh windows/setup.ps1`. Expected: every tool installs, and only `key`, `gateway` and `chain` fail. 9router still answers on 20128.

- [ ] **Step 8 (user): Sign in.** In EasyCLIProxyAPI, start the proxy, sign in to 4 Codex accounts and 1 Claude account, and turn on start with Windows. Leave LAN access off. Do **not** use its one-click setup for Oh My Pi: that skips Caveman.

- [ ] **Step 9: Run setup again** and paste the key. Expected: every check prints `OK`. Then `netstat -ano | findstr "8317 8788"` shows only `127.0.0.1`.

- [ ] **Step 10: Commit** `feat: Windows setup and health check`

---

### Task 4: Prove the whole path

**Files:**
- Create: `tests/live/chain.mjs` (run by hand; uses a little quota)

**Interfaces:**
- Consumes: the running chain from Task 3 and the tool name from Task 2.

- [ ] **Step 1: Write `tests/live/chain.mjs`.** Take the model id from `process.argv[2]`. POST a streaming request to `http://127.0.0.1:8788/compat/ecpa/v1/responses` whose input is a user question, a `bash` function call, and its output: 3,000 lines of `INFO worker <n> heartbeat ok` with one `ERROR disk full` in the middle. Send it twice and assert:
  - With `mcp__caveman__caveman_retrieve` in `tools`: status 200, and `x-caveman-tokens-after` is less than half of `x-caveman-tokens-before`.
  - Without it: status 200, and neither header is present.

  Do not use `x-cave-optimization` for this. Caching changes set it too, so it can look successful when nothing was compressed.

- [ ] **Step 2: List the real model ids:** `omp models ecpa`. Expected: includes the GPT and Claude models used today (`gpt-6.2-sol`, `claude-opus-5-6`). Use the listed spelling from here on. The list must show a context of 500000 for `gpt-6.2-sol` and 272000 for `gpt-6.3-astra`, the same as 9router today. If a model is spelled differently, fix its name under `modelOverrides` too.

- [ ] **Step 3: Run `node tests/live/chain.mjs gpt-6.2-sol`, then with `claude-opus-5-6`.** Expected: both assertions pass for both. If the first fails, compression is not happening: stop and fix it before going on.

- [ ] **Step 4: Prove OMP can answer through it**

```bash
omp -p --model ecpa/gpt-6.2-sol "Reply with exactly: chain-ok"
omp -p --model ecpa/claude-opus-5-6 "Reply with exactly: chain-ok"
```

Expected: `chain-ok` twice. If Claude returns a 400 about `strict`, add `disableStrictTools: true` to `shared/omp/models.yml`.

- [ ] **Step 5: Prove recovery inside OMP.** Compress a 3,000-line file with `~/.caveman/bin/caveman-engine compress`, take the `ccr_` handle from the output, and check `caveman-engine retrieve <handle>` returns the same bytes. Then run `omp -p --model ecpa/gpt-6.2-sol "Call mcp__caveman__caveman_retrieve with recovery_handle <handle>. Reply with only the first line."` Expected: the file's first line.

- [ ] **Step 6: Commit** `test: live check for compression and recovery`

---

### Task 5: Index this PC's projects

**Files:** none in the repo. This also proves the commands used in the project guide.

- [ ] **Step 1: CodeGraph.** Run `codegraph init --local-only` in `D:\project\agent-dotfiles` and in `D:\project\paseo`. Expected: `codegraph status` shows files and symbols, and `git status` in paseo shows nothing new. Then, in `agent-dotfiles`, run `omp -p --model ecpa/gpt-6.2-sol "Use codegraph_explore to find applyConfig. Reply with its file path."` Expected: `shared/apply-config.mjs`. If OMP cannot start the server on Windows, make `apply-config.mjs` write `codegraph.cmd` as the command there, and add a test for it.
- [ ] **Step 2: QMD.** First put its data on `D:`, because `C:` had only 11 GB free on 2026-12-25, before any install: create `D:\.cache\qmd`, then `New-Item -ItemType Junction -Path ~\.cache\qmd -Target D:\.cache\qmd`. Then, for each folder directly in `D:\project` that contains Markdown, run `qmd collection add <folder> --name <name>`, where the name is the folder name in lowercase with spaces as `-`. Then run `qmd update`. Expected: `qmd collection list` shows them, with no files from `node_modules`.
- [ ] **Step 3: QMD models.** Run `qmd embed`, then `qmd query "how do plugins work" -c paseo`. The three models total about 2 GB. Expected: results from paseo's docs, and the model files are in `D:\.cache\qmd\models`. If `query` takes longer than 30 seconds on this PC's integrated graphics, say so in the guide.
- [ ] **Step 4: CASS.** `cass sources agents list --json` shows Antigravity excluded. Then run `cass index --full`. Expected: `cass search "paseo" --mode lexical --no-maintenance --robot --limit 3` returns Codex or OMP sessions.
- [ ] **Step 5: Semble.** `semble search "start a new agent session" D:\project\paseo --top-k 5`. Expected: file paths with line numbers.
- [ ] **Step 6: Check `C:` still has at least 8 GB free.** If not, stop and ask the user what to clear. The npm download cache is 2.4 GB and safe to clear with `npm cache clean --force`. Record the QMD junction from Step 2 in the Windows guide as an optional step for small `C:` drives.

---

### Task 6: NixOS

**Files:**
- Create: `flake.nix`, `linux/home.nix`, `linux/system.nix`, `linux/setup.sh`, `.github/workflows/check.yml`

**Interfaces:**
- Consumes: `shared/apply-config.mjs`, `shared/check.mjs`.
- Produces: flake outputs `homeManagerModules.default`, `nixosModules.default` and `checks.x86_64-linux.home`.
- Produces: `linux/setup.sh [--tools-only]`, and in it `fetch_release <owner/repo> <asset-pattern> <dest-dir>`, which Task 7 reuses by sourcing the file.

- [ ] **Step 1: Write `flake.nix`.** Inputs: `nixpkgs` (nixos-unstable), `home-manager`, `omp` (`github:can1357/oh-my-pi/nix-release`), `qmd` (`github:tobi/qmd`). The check builds a Home Manager configuration for user `ci` with `stateVersion = "26.05"`.
- [ ] **Step 2: Write `linux/system.nix`:** only `programs.nix-ld.enable = true;`. It lets the downloaded EasyCLIProxyAPI and CASS programs run on NixOS.
- [ ] **Step 3: Write `linux/home.nix`.**
  - Packages: `omp` and `qmd` from their flakes; `codegraph ast-grep uv nodejs jq curl` from nixpkgs. Add `~/.local/bin` to the session path.
  - User service `ecpa-web`: `%h/.local/opt/ecpa/EasyCLIProxyAPI-web --host 127.0.0.1 --port 9317 --data-dir %h/.local/share/ecpa`, with `NIX_LD=/run/current-system/sw/share/nix-ld/lib/ld.so` and `NIX_LD_LIBRARY_PATH=/run/current-system/sw/share/nix-ld/lib`.
  - User service `caveman-proxy`: `%h/.caveman/bin/caveman-proxy`, with `CAVE_SSRF_ALLOWLIST=127.0.0.1` and `CAVEMAN_CACHE_WARM=off`.
  - Both: `Restart=on-failure`, start with `default.target`, and `ConditionPathExists` on their program, so a first rebuild before setup does not fail.
- [ ] **Step 4: Write `linux/setup.sh`** (`set -euo pipefail`; does nothing when sourced).
  - `fetch_release` reads the latest release from the GitHub API, downloads the matching asset, and compares its SHA-256 with the API's `digest` field. Missing or different digest: delete the download and exit 1.
  - Tools: `EasyCLIProxyAPI-web-v*-Linux-amd64.tar.gz` into `~/.local/opt/ecpa`; `cass-linux-amd64.tar.gz` into `~/.local/bin`; `uv tool install semble`; `npm install -g --prefix ~/.local @caveman-ai/cli`; `caveman setup --install`.
  - `--tools-only` stops here. Otherwise do what Windows setup items 7, 8, 9, 11 and 12 do, and restart both services before the check. For item 11, point the user to `http://127.0.0.1:9317` instead of the desktop app.
- [ ] **Step 5: Write `.github/workflows/check.yml`** for every push, on `ubuntu-latest`. The runner has no Nix or uv, so install Nix with `cachix/install-nix-action`, then run everything inside `nix shell nixpkgs#nodejs nixpkgs#uv nixpkgs#shellcheck`: `node --test "tests/*.test.mjs"`; `shellcheck linux/*.sh`; `nix flake check`, then upload `flake.lock` as an artifact; `linux/setup.sh --tools-only`, then `cass --version`, `semble --version`, and a check that `~/.caveman/bin/caveman-proxy` and `~/.local/opt/ecpa/EasyCLIProxyAPI-web` exist.
- [ ] **Step 6: Commit** `feat: NixOS module and setup`
- [ ] **Step 7: Check for secrets, then publish.** `git grep -nE "sk-[A-Za-z0-9_-]{16,}"` must print nothing. Then run `gh repo create RyuuseiAkira/agent-dotfiles --private --source . --push`.
- [ ] **Step 8: Run `gh run watch --exit-status`.** Expected: every job passes.
- [ ] **Step 9: Save the lock file.** This PC has no Nix, so take `flake.lock` from that run with `gh run download`, commit it as `chore: lock Nix inputs`, and push. Expected: the next run passes too.

---

### Task 7: Update scripts

**Files:**
- Create: `windows/update.ps1`, `linux/update.sh`

**Interfaces:**
- Consumes: `fetch_release` from `linux/setup.sh`, `shared/apply-config.mjs`, `shared/check.mjs`.

Both scripts, in order: refuse to run inside OMP; save current versions to `~/.agent-dotfiles/versions-<yyyy-MM-dd-HHmm>.txt`; `git pull --ff-only`; update the tools; apply the config; restart Caveman and EasyCLIProxyAPI; run the check; print old and new versions side by side. Stop at the first failed command, name it, and print the path of the saved versions file.

- [ ] **Step 1: Write the refusal first, in both scripts.** Walk up the parent processes. If one is named `omp`, print `Run this from a normal terminal. It restarts the proxy OMP is using.` and exit 2.
- [ ] **Step 2: Test it.** From an OMP session run `pwsh windows/update.ps1`. Expected: that message, exit code 2, and no version file.
- [ ] **Step 3: Finish `windows/update.ps1`.** Close EasyCLIProxyAPI first, because Scoop cannot replace a running app. Then:

```powershell
scoop update; scoop update uv easycliproxyapi cass   # add ast-grep only if Scoop installed it
npm install -g @colbymchenry/codegraph@latest @tobilu/qmd@latest @caveman-ai/cli@latest
caveman setup --install
uv tool upgrade semble
omp update
omp plugin marketplace update ponytail; omp plugin upgrade ponytail@ponytail
```

  Two Scoop details:
  - `scoop update <app>` skips an app Scoop did not install and still exits 0. On this PC `ast-grep` came from Python, so leave it alone and print where it came from. OMP uses its own built-in copy.
  - Because of that exit code, run `scoop status` afterwards and stop if `uv`, `easycliproxyapi` or `cass` is still listed as outdated.

- [ ] **Step 4: Finish `linux/update.sh`.** Use `fetch_release` for EasyCLIProxyAPI and CASS, then the npm Caveman, `caveman setup --install`, Semble and Ponytail lines above. OMP, CodeGraph, QMD and ast-grep come from Nix, so end by printing the two commands the user runs in their own system flake:

```bash
nix flake update agent-dotfiles agent-dotfiles/omp agent-dotfiles/qmd nixpkgs
nh os switch
```

- [ ] **Step 5 (user): Run `pwsh windows/update.ps1` in a normal terminal, twice.** Expected: every check is `OK` both times, the second run shows no version changes, and the EasyCLIProxyAPI sign-ins are still there.
- [ ] **Step 6: Commit** `feat: update scripts`
- [ ] **Step 7: Push and run `gh run watch --exit-status`.** Expected: `shellcheck` passes on `update.sh`.

---

### Task 8: Guides

**Files:**
- Create: `README.md`, `docs/setup-windows.md`, `docs/setup-nixos.md`, `docs/project-setup.md`, `docs/updating.md`, `docs/troubleshooting.md`

Write these from what Tasks 3 to 7 actually printed, not from memory.

- [ ] **Step 1: `README.md`** (one screen). The request path as a picture, one line per tool saying what it is for, a quick start for each system, and links to the guides.
- [ ] **Step 2: `docs/setup-windows.md`.** A new PC from nothing: install Scoop, Git, Node and OMP, clone the repo, run `setup.ps1`, sign in, copy the key, and choose an `ecpa/...` model in Paseo. Include the warning about one-click Oh My Pi setup.
- [ ] **Step 3: `docs/setup-nixos.md`.** The exact lines to add to the reader's own flake (the input `git+ssh://git@github.com/RyuuseiAkira/agent-dotfiles`, `nixosModules.default`, `homeManagerModules.default`), rebuild, run `linux/setup.sh`, find the first web UI password with `journalctl --user -u ecpa-web`, and sign in at `http://127.0.0.1:9317`. State at the top: built by GitHub Actions, not yet run on a real NixOS machine.
- [ ] **Step 4: `docs/project-setup.md`.** This is the guide the user asked for by name. For each tool: what it does in one sentence, setup, how to check it worked, how to refresh, how to leave files out, and how to remove it.

| Tool | Set up in a project | Keep fresh | Leave files out | Remove |
| --- | --- | --- | --- | --- |
| CodeGraph | `codegraph init --local-only`, then `codegraph status` | Automatic while OMP is open. After an upgrade: `codegraph index` | `.gitignore`, or `exclude` in `codegraph.json` | `codegraph uninit` |
| QMD | `qmd collection add . --name <project>`; `qmd context add qmd://<project> "<what these docs are>"`; `qmd update`; `qmd embed` | `qmd update`, then `qmd embed` | `ignore:` in `~/.config/qmd/index.yml` | `qmd collection remove <project>` |
| Semble | Nothing. First search builds its index | Automatic | `.sembleignore` | `semble clear index` |
| ast-grep | Nothing | Nothing | `.gitignore` | Nothing |
| CASS | Nothing per project. It covers the whole PC | `cass index` | `cass sources agents exclude <agent> --keep-indexed-data` | See its own docs |

  Then add: a "which one do I use?" table with one real example question per tool, a copy-paste block that sets up a new project in one go, and what to ask OMP to confirm that it uses them.
- [ ] **Step 5: `docs/updating.md`.** How to run each update script, why to let open chats finish first (the proxy restarts under them), why not from inside OMP, why not to use EasyCLIProxyAPI's own updater (Scoop would lose track of the version), and how to go back to a version from the saved file.
- [ ] **Step 6: `docs/troubleshooting.md`.** One entry per check in `check.mjs` with its fix, `caveman stats` to see savings, how to bypass Caveman (change the port in `baseUrl` to `8317` and drop `/compat/ecpa`), and the full rollback to 9router from Task 9.
- [ ] **Step 7: Test the project guide.** Follow its copy-paste block exactly in `D:\project\Locket`. Expected: each "you should see" line matches. Fix the guide where it does not.
- [ ] **Step 8: Commit** `docs: setup, project, update and troubleshooting guides`

---

### Task 9: Switch over from 9router

Do this last. It changes what new chats use.

- [ ] **Step 1: Record the current value:** `omp config get modelRoles`. If it has roles other than `default`, keep them in the next command.
- [ ] **Step 2: Switch OMP:** `omp config set modelRoles '{"default":"ecpa/gpt-6.2-sol:medium"}'`
- [ ] **Step 3 (user): In Paseo, open a new chat with an `ecpa/...` model** and give it a real task in the paseo repo. Expected: it answers, uses `codegraph_explore`, and `caveman stats` shows compressed requests.
- [ ] **Step 4 (user): In EasyCLIProxyAPI, use one-click setup for Claude Code.** Claude Code still points at 9router and stops working after Step 5 otherwise.
- [ ] **Step 5 (user, once no 9router chat is running): Turn off 9router's autostart.** Older chats still use a `9router/...` model, so pick an `ecpa/...` model in each one before continuing it. Move `9router.vbs` from the Startup folder to `~\.agent-dotfiles\disabled\`, then quit 9router, which also stops Headroom. Expected: nothing listens on 20128 or 8787, and the new chat still works.
- [ ] **Step 6: Test the rollback once.** Start 9router, run `omp -p --model 9router/cx/gpt-6.2-sol "Reply with exactly: back"`, expect `back`, then quit it again. Full rollback, for the guide: move `9router.vbs` back, start it, and set `modelRoles` to the value from Step 1.
- [ ] **Step 7: Restart the PC (user), then run `node shared/check.mjs`.** Expected: every check is `OK` with nothing started by hand.
- [ ] **Step 8: Push the final state.** After a week without problems, 9router and Headroom can be uninstalled; that is the user's call.
