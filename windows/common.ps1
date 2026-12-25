function Invoke-Step {
    param([string]$Name, [scriptblock]$Command)
    $global:LASTEXITCODE = 0
    try {
        & $Command
        if ($LASTEXITCODE -ne 0) { throw "exit $LASTEXITCODE" }
    } catch { throw "$($Name): $_" }
}

function Add-ToolkitPath {
    # Scoop sets these for new terminals, but a running Paseo daemon may not have inherited them.
    foreach ($name in @('UV_TOOL_DIR', 'UV_TOOL_BIN_DIR', 'UV_CACHE_DIR', 'UV_PYTHON_INSTALL_DIR', 'UV_PYTHON_BIN_DIR')) {
        $value = [Environment]::GetEnvironmentVariable($name, 'User')
        if ($value -and -not [Environment]::GetEnvironmentVariable($name, 'Process')) {
            [Environment]::SetEnvironmentVariable($name, $value, 'Process')
        }
    }
    $dirs = @((Join-Path $HOME '.local/bin'), (Join-Path $env:APPDATA 'npm'))
    if (Get-Command uv -ErrorAction SilentlyContinue) { $dirs += Invoke-Step 'Locate uv tool executables' { uv tool dir --bin } }
    foreach ($dir in $dirs) {
        if (($env:PATH -split ';') -notcontains $dir) { $env:PATH = "$dir;$env:PATH" }
    }
}

function Assert-SystemSpace {
    $drive = (Get-Item $env:SystemDrive\).PSDrive
    if ($drive.Free -lt 8GB) { throw "Free at least 8 GB on $($drive.Name): before continuing." }
}

function Start-Ecpa {
    if (Get-Process EasyCLIProxyAPI -ErrorAction SilentlyContinue) { return }
    $prefix = Invoke-Step 'Find EasyCLIProxyAPI' { scoop prefix easycliproxyapi }
    Start-Process (Join-Path $prefix 'EasyCLIProxyAPI.exe')
}

function Start-Caveman {
    param([string]$Launcher)
    $listeners = @(Get-NetTCPConnection -State Listen -LocalPort 8788 -ErrorAction SilentlyContinue)
    if ($listeners.LocalAddress | Where-Object { $_ -ne '127.0.0.1' }) { throw 'Port 8788 is not loopback-only.' }
    if (-not $listeners) { Start-Process wscript.exe -ArgumentList ('"{0}"' -f $Launcher) }
    for ($i = 0; $i -lt 25; $i++) {
        try {
            $probe = Invoke-WebRequest 'http://127.0.0.1:8788/health/live' -TimeoutSec 2
            if ($probe.StatusCode -eq 200) { return }
        } catch { Start-Sleep -Milliseconds 200 }
    }
    throw 'Caveman did not become healthy at 127.0.0.1:8788.'
}

function Install-CavemanLauncher {
    $target = Join-Path ([Environment]::GetFolderPath('Startup')) 'agent-dotfiles-caveman.vbs'
    $source = Join-Path $PSScriptRoot 'caveman.vbs'
    if ((Test-Path -LiteralPath $target) -and (Get-FileHash $source).Hash -ne (Get-FileHash $target).Hash) {
        if (-not (Test-Path -LiteralPath "$target.agent-dotfiles.bak")) { Copy-Item -LiteralPath $target -Destination "$target.agent-dotfiles.bak" }
    }
    if (-not (Test-Path -LiteralPath $target) -or (Get-FileHash $source).Hash -ne (Get-FileHash $target).Hash) {
        Copy-Item -LiteralPath $source -Destination $target
    }
    return $target
}
