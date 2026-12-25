# OMP agent toolkit

Windows 11 and NixOS, x86-64. The model proxies listen only on this machine.

```text
Paseo → OMP → Caveman :8788 → EasyCLIProxyAPI :8317 → Codex / Claude
```

| Tool | What it does |
| --- | --- |
| EasyCLIProxyAPI | Signs in to provider accounts and serves their models locally. |
| Caveman Engine | Shortens eligible tool output and keeps the original available for recovery. |
| Ponytail Lite | Asks OMP to make smaller changes and write shorter replies. |
| CodeGraph | Finds code relationships, callers, and source locations. |
| Semble | Finds code from a description. |
| ast-grep | Matches code by its syntax. |
| QMD | Searches Markdown and notes. |
| CASS | Searches past agent sessions on this machine. |

- **Windows:** [install prerequisites and run `windows/setup.ps1`](docs/setup-windows.md).
- **NixOS:** [add the flake modules, then run `bash linux/setup.sh`](docs/setup-nixos.md).
- **After setup:** [add a project](docs/project-setup.md), [update or roll back](docs/updating.md), or [diagnose a connection](docs/troubleshooting.md).

Keep your current provider until `node shared/check.mjs` passes and a fresh Paseo chat works through `ecpa/…`. Never put your client key or OAuth files in this repo.
