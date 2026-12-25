#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/common.ps1"
$root = Split-Path $PSScriptRoot -Parent
$versions = $null

try {
    $parent = (Get-CimInstance Win32_Process -Filter "ProcessId=$PID").ParentProcessId
    while ($parent) {
        $process = Get-CimInstance Win32_Process -Filter "ProcessId=$parent"
        if (-not $process) { break }
        if ($process.Name -in @('omp', 'omp.exe')) {
            [Console]::Error.WriteLine('Run this from a normal terminal. It restarts the proxy OMP is using.')
            exit 2
        }
        $parent = $process.ParentProcessId
    }
    Assert-SystemSpace
    Add-ToolkitPath
    function Get-ToolkitVersions {
        foreach ($tool in @('omp','codegraph','semble','qmd','cass','caveman','ast-grep','uv')) {
            $version = Invoke-Step "Read $tool version" { & $tool --version }
            [pscustomobject]@{ Tool = $tool; Version = ($version -join ' ').Trim() }
        }
        $ecpa = Invoke-Step 'Read EasyCLIProxyAPI version' { (Get-Item (Join-Path (scoop prefix easycliproxyapi) 'EasyCLIProxyAPI.exe')).VersionInfo.ProductVersion }
        [pscustomobject]@{ Tool = 'EasyCLIProxyAPI'; Version = $ecpa }
        $plugins = Invoke-Step 'Read Ponytail version' { omp plugin list --json | ConvertFrom-Json }
        [pscustomobject]@{ Tool = 'Ponytail'; Version = ($plugins.marketplace | Where-Object id -eq 'ponytail@ponytail').entries.version -join ', ' }
        $revision = Invoke-Step 'Read dotfiles revision' { git -C $root rev-parse --short HEAD }
        [pscustomobject]@{ Tool = 'agent-dotfiles'; Version = $revision }
    }
    $before = @(Get-ToolkitVersions)
    $state = Join-Path $HOME '.agent-dotfiles'
    New-Item -ItemType Directory -Path $state -Force | Out-Null
    $versions = Join-Path $state "versions-$(Get-Date -Format 'yyyy-MM-dd-HHmmss-fff').txt"
    $before | ForEach-Object { "$($_.Tool)`t$($_.Version)" } | Set-Content -LiteralPath $versions
    Write-Host "Previous versions: $versions"
    Invoke-Step 'Fast-forward dotfiles' { git -C $root pull --ff-only }

    $npmRoot = Invoke-Step 'Locate global npm packages' { npm root --global }
    $updates = @(Get-ToolkitNpmUpdates $npmRoot)
    if ($updates -like '@colbymchenry/codegraph@*') { Assert-ToolkitCodeGraphIdle $npmRoot }
    if ($updates) { Invoke-Step 'Update npm tools' { npm install --global @updates } }
    else { Write-Host 'npm tools are already up to date.' }

    $app = Get-Process EasyCLIProxyAPI -ErrorAction SilentlyContinue
    if ($app) {
        $app | ForEach-Object { [void]$_.CloseMainWindow() }
        $app | Wait-Process -Timeout 8 -ErrorAction SilentlyContinue
    }
    $prefix = Invoke-Step 'Find EasyCLIProxyAPI' { scoop prefix easycliproxyapi }
    $running = Get-Process EasyCLIProxyAPI,cli-proxy-api -ErrorAction SilentlyContinue | Where-Object Path -like "$prefix*"
    if ($running -or (Get-Process EasyCLIProxyAPI -ErrorAction SilentlyContinue)) { throw 'Quit EasyCLIProxyAPI from its tray menu, stop its core, then rerun.' }
    Stop-ToolkitCaveman

    Invoke-Step 'Refresh Scoop buckets' { scoop update }
    $apps = @(Invoke-Step 'List Scoop apps' { (scoop list).Name })
    $managed = @('uv', 'easycliproxyapi', 'cass', 'ast-grep' | Where-Object { $_ -in $apps })
    foreach ($tool in @('uv', 'cass', 'ast-grep') | Where-Object { $_ -notin $apps }) {
        Write-Host "$tool is not Scoop-managed: $((Get-Command $tool).Source)"
    }
    if ($managed) { Invoke-Step 'Update Scoop apps' { scoop update @managed } }
    $outdated = @(Invoke-Step 'Check Scoop update status' { (scoop status).Name } | Where-Object { $_ -in $managed })
    if ($outdated) { throw "Scoop still reports outdated: $($outdated -join ', ')" }
    Invoke-Step 'Update Caveman binaries' { caveman setup --install }
    Invoke-Step 'Update Semble' { uv tool upgrade semble }
    Invoke-Step 'Update OMP' { omp update }
    Invoke-Step 'Refresh Ponytail marketplace' { omp plugin marketplace update ponytail }
    Invoke-Step 'Update Ponytail' { omp plugin upgrade ponytail@ponytail }
    Assert-SystemSpace
    Invoke-Step 'Apply toolkit config' { node (Join-Path $root 'shared/apply-config.mjs') }
    Start-Ecpa
    Start-Caveman (Install-CavemanLauncher)
    Invoke-Step 'Check updated toolkit' { node (Join-Path $root 'shared/check.mjs') --wait-for-gateway }
    $after = Get-ToolkitVersions
    $before | ForEach-Object {
        $item = $_
        [pscustomobject]@{ Tool = $item.Tool; Old = $item.Version; New = ($after | Where-Object Tool -eq $item.Tool).Version }
    } | Format-Table -AutoSize -Wrap
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    if ($versions) {
        [Console]::Error.WriteLine("Previous versions: $versions")
        [Console]::Error.WriteLine('After fixing the error, rerun windows/setup.ps1 to bring the proxies back up.')
    }
    exit 1
}
