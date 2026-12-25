# Troubleshoot the toolkit

From the clone run `node shared/check.mjs`. A healthy setup prints six `OK` lines.

| Failed check | What to do |
| --- | --- |
| `tools` | Install the named tools with the setup script. Open a new terminal and restart the Paseo daemon. `uv tool dir --bin` gives the Semble executable directory; add it to `PATH` if necessary. |
| `key` | Run setup and paste the EasyCLIProxyAPI client key at the hidden prompt. If it changed, use `node shared/save-key.mjs` with stdin from a trusted local source or move the stale `ecpa.key` aside before rerunning setup. Do not pass keys as arguments. |
| `gateway` | Start EasyCLIProxyAPI and its core on `127.0.0.1:8317`, and confirm at least one provider login. For HTTP 401/403, replace the saved client key. |
| `caveman` | On Windows rerun `windows/setup.ps1`; on NixOS run `systemctl --user restart caveman-proxy`. Its health endpoint should return HTTP 200 at `http://127.0.0.1:8788/health/live`. |
| `chain` | Fix `gateway` and `caveman` first. Then rerun setup to restore the loopback upstream and restart Caveman. The checks compare model counts through and around Caveman. |
| `config` | Run `node shared/apply-config.mjs`. It shows changed paths. If it names malformed JSON or unsupported YAML, fix that file before retrying; parse errors stop all config writes. |

`caveman stats` shows savings when the proxy has processed eligible requests. A short reply may not compress anything. Run `node tests/live/chain.mjs gpt-6.2-sol` and `node tests/live/chain.mjs claude-opus-5-6` after sign-in to test streamed compression and pass-through. These calls use provider quota.

To bypass Caveman temporarily, change `ecpa.baseUrl` in the active `models.yml` provider block to `http://127.0.0.1:8317/v1`. OMP still uses the same key, but Caveman compression stops. A setup rerun restores the managed URL. For a new GPT model, add its real provider context size under `modelOverrides` in the clone's `shared/omp/models.yml`, then rerun setup. Don't add it only to the active `models.yml`; setup replaces the managed `ecpa` block.

## Switch from 9router

1. Do not switch while any chats still depend on 9router. Pass the checks above, run `omp models ecpa`, and verify a fresh Paseo chat using `ecpa/gpt-6.2-sol` can answer and use CodeGraph. Verify a Claude chat too.
2. Save `omp config get modelRoles --json` before changing it. If `default` is the only role, run `omp config set modelRoles '{"default":"ecpa/gpt-6.2-sol:medium"}'`. If other roles exist, keep them in the JSON. Check the value with `omp config get modelRoles`.
3. If Claude Code used 9router, use EasyCLIProxyAPI's Claude Code setup and check it separately. **Do not use its Oh My Pi setup.** Change older Paseo chats to an `ecpa/…` model before resuming them.
4. When no 9router chats are active, move `9router.vbs` from Windows Startup (`shell:startup`) to `~/.agent-dotfiles/disabled/`, then quit 9router. Confirm ports 20128 and 8787 are closed and the new chat still answers. After reboot, run `node shared/check.mjs` without starting anything manually.

## Roll back to 9router

Restore `9router.vbs` to Windows Startup and launch it. Test it with `omp -p --model 9router/cx/gpt-6.2-sol 'Reply with exactly: back'`; expect `back`. Restore the original `modelRoles` JSON you saved. Existing chats keep their own model selection; change it explicitly if needed. Leave 9router and Headroom installed until the replacement has proved reliable.
