# Update the toolkit

Let open chats finish first. The updater restarts both model proxies. Use a normal terminal, not an OMP tool call; the script refuses to stop the proxy under its own session. On Windows, close EasyCLIProxyAPI with **Quit** in the tray and close other OMP sessions before updating. Use Scoop, not EasyCLIProxyAPI's in-app updater, so Scoop keeps the installed version and its persisted sign-in data in sync.

- **Windows:** run `pwsh -NoProfile -File windows/update.ps1` from the clone.
- **NixOS:** run `bash linux/update.sh` from the clone. Then, in your system flake, run `nix flake update agent-dotfiles agent-dotfiles/omp agent-dotfiles/qmd nixpkgs` followed by `nh os switch` to update Nix-managed tools. The script prints these commands but does not change your system flake.

The script prints the path of a `~/.agent-dotfiles/versions-*.txt` file before updating. It fast-forwards the checkout, updates the tools, reapplies managed settings, and prints both versions. Reopen Paseo and test a fresh `ecpa/…` chat. If the script exits early, it names the failed command and the versions file. Use the platform guide to start the services again after fixing the failure.

On Windows, the updater leaves npm packages alone when they already match the registry's latest version. If a CodeGraph upgrade is needed and its executable is in use, close Codex Desktop or other apps running CodeGraph's MCP server, then rerun. The updater does not stop those apps for you.

## Roll back

1. Read the saved versions file. For tools installed with npm, run `npm install -g @tobilu/qmd@VERSION` (for example), with the previous version. On NixOS use `--prefix "$HOME/.local"` for the Caveman CLI. Then run `caveman setup --install` if you changed Caveman. For Semble use `uv tool install --force 'semble==VERSION'`. Check each with its `--version` command.
2. For Scoop apps, run `scoop reset app@version` if you still have the old version installed. Run `scoop list` to verify. On NixOS use `nh os rollback` for the system generation or restore the previous system `flake.lock` and rebuild. For the Linux standalone releases, use the previous release archive from the upstream release page, verify its published digest, and re-install to the same directory without replacing the separate EasyCLIProxyAPI data directory.
3. To reapply old dotfiles, create a separate checkout at the recorded revision and run its `node shared/apply-config.mjs`. The first `*.agent-dotfiles.bak` beside each managed file is the original pre-setup version, not a rolling backup. Don't replace a whole file if it would erase newer unrelated settings.
4. Restart services and run `node shared/check.mjs`. All six checks should pass. If you need a working provider immediately, [restore 9router](troubleshooting.md#roll-back-to-9router).
