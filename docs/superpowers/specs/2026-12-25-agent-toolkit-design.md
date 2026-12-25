# Agent toolkit: design

## Goal

One private repo, `agent-dotfiles`, that sets up the same OMP toolkit on Windows and NixOS, keeps it updated, and explains it in plain language.

## Request path

```text
Paseo -> OMP -> Caveman Engine (127.0.0.1:8788) -> EasyCLIProxyAPI (127.0.0.1:8317) -> Codex and Claude accounts
```

This replaces 9router (`:20128`), Headroom (`:8787`) and the Ponytail text 9router injects.

## Decisions

| Topic | Decision | Reason |
| --- | --- | --- |
| Repo | Separate private repo `RyuuseiAkira/agent-dotfiles`, local path `D:\project\agent-dotfiles`. `akira-dots` is never edited by us. | User's choice |
| Systems | Windows 11 and NixOS, x86_64 | User's choice |
| Model gateway | EasyCLIProxyAPI. Desktop app on Windows, headless `ecpa-web` on NixOS | User's choice; the desktop app needs GTK/WebKit |
| Compression | Caveman Engine, `mode: compress`, `savings_profile: standard` | `max` also lowers reasoning effort on short follow-up turns |
| Recovery | OMP extension that registers `mcp__caveman__caveman_retrieve` | See "Caveman and OMP" |
| Ponytail | OMP plugin, default mode `lite` | 9router no longer injects it |
| CodeGraph | MCP server in OMP, one index per project | Its installer has no OMP target |
| ast-grep | OMP's built-in tool (`astGrep.enabled`), plus the CLI for terminal use | Already built in |
| Semble, QMD, CASS | Command-line tools, no MCP | Fewer tool definitions in every request |
| Tool guidance | `~/.omp/agent/RULES.md` | OMP subagents do not receive a global `AGENTS.md`, but do receive `RULES.md` |
| CASS sources | Antigravity excluded | About 20 GB of history; `C:` has 11 GB free |
| Old setup | 9router stays installed for rollback, autostart off after cutover | The current chat runs through it |

## Caveman and OMP

Read from the Caveman v5.1.0 source and the OMP docs:

- Caveman compresses a streaming request from an unknown client only when the request lists a recovery tool whose name is on a fixed list. Otherwise it passes the request through unchanged.
- `mcp__caveman__caveman_retrieve` is on that list.
- OMP names MCP tools `mcp__<server>_<tool>` and drops a repeated server prefix, so Caveman's own MCP server would appear as `mcp__caveman_retrieve`. That is not on the list, so nothing would be compressed.
- An OMP extension can register a tool under any name. It calls `caveman-engine retrieve <handle>`, which reads the same `~/.caveman/ccr.db` the proxy writes.
- Setting `CAVEMAN_RECOVERY=mcp` would force compression without the tool. Rejected: a subagent without the tool could lose text it cannot get back.

Caveman also blocks loopback upstreams unless `CAVE_SSRF_ALLOWLIST` names the host.

## Secrets

- The EasyCLIProxyAPI client key (`sk-...`) lives only in `~/.omp/agent/ecpa.key`. `models.yml` reads it with a command.
- OAuth sign-in files stay in EasyCLIProxyAPI's own data folder.
- Neither is ever committed.

## What a person must do by hand

- Sign in to 4 Codex accounts and 1 Claude account in EasyCLIProxyAPI.
- Copy the client key once per machine.
- On NixOS, add this repo to their own system flake and rebuild.

## Known limits

- EasyCLIProxyAPI's model list has no context sizes, so `models.yml` sets them for the GPT models. A new GPT model needs its own line there, or OMP may let a chat grow past the real limit.
- No Nix or WSL on the Windows PC. GitHub Actions builds the Nix module and runs the Linux installer; the full NixOS path is unproven until it runs on the real machine.
- If Caveman or EasyCLIProxyAPI is down, OMP has no models. Docs must include the rollback.
- Caveman on Windows starts at sign-in and is not restarted after a crash.
