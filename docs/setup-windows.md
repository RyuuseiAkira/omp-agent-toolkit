# Set up on Windows 11

Use a normal PowerShell 7 terminal. You need Windows x86-64 and at least 8 GB free on `C:` after installation. Large local indexes need extra headroom, even when their files live on another drive.

1. [Install PowerShell 7](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows) and [Scoop](https://scoop.sh/), then reopen the terminal. `scoop --version` should print the Scoop version.
2. Run `scoop install git nodejs-lts`. `git --version` and `node --version` should print their versions. Node must be 22.13 or newer.
3. [Install Oh My Pi](https://github.com/can1357/oh-my-pi#installation). `omp --version` should print the installed version.
4. Clone the private repo with an authorized GitHub SSH key:

   ```powershell
   git clone git@github.com:RyuuseiAkira/agent-dotfiles.git
   Set-Location agent-dotfiles
   pwsh -NoProfile -File windows/setup.ps1
   ```

   Setup launches Caveman and EasyCLIProxyAPI. It can report `FAIL key`, `FAIL gateway`, and `FAIL chain` until you sign in. It does not change OMP's default model.

5. In EasyCLIProxyAPI, start the proxy and sign in to your Codex and Claude accounts. Enable start with Windows. Leave LAN access off; the proxy should listen on `127.0.0.1:8317`. **Do not use one-click setup for Oh My Pi**; it skips Caveman.
6. In EasyCLIProxyAPI's **API Keys** settings, replace the public default key with a generated `sk-` key and save it. Copy this **client API key**, not the management password. Run `pwsh -NoProfile -File windows/setup.ps1` again and paste it into the masked prompt. All six checks should say `OK`. Never paste the key into a chat.
7. Restart the Paseo daemon or app so new sessions get the updated `PATH`. In a new chat pick `ecpa/gpt-6.2-sol` explicitly. Keep 9router running until you have [verified the new model path](troubleshooting.md#switch-from-9router).

## Optional: put QMD's cache on another drive

Before indexing, check `Get-Item "$HOME\.cache\qmd" -ErrorAction SilentlyContinue`. If it already exists, close QMD and move the directory to the target drive first; don't overwrite either directory. For a fresh cache:

```powershell
New-Item -ItemType Directory -Force -Path "$HOME\.cache", 'D:\.cache\qmd' | Out-Null
New-Item -ItemType Junction -Path "$HOME\.cache\qmd" -Target 'D:\.cache\qmd'
```

The second command should show a junction to `D:\.cache\qmd`. QMD puts its SQLite database and model downloads there. Watch free space on `C:` too: Windows can still grow its pagefile during embedding.
