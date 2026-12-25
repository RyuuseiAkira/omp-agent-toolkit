#Requires -Version 7.0
param([switch]$NonInteractive)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/common.ps1"
$shared = Join-Path $PSScriptRoot '../shared'

try {
    Assert-SystemSpace
    $required = [ordered]@{ scoop = 'See https://scoop.sh'; git = 'scoop install git'; node = 'scoop install nodejs-lts'; omp = 'See https://github.com/can1357/oh-my-pi#installation' }
    foreach ($command in $required.Keys) {
        if (-not (Get-Command $command -ErrorAction SilentlyContinue)) { throw "$command is missing. $($required[$command])" }
    }
    if ([version]((node --version).TrimStart('v')) -lt [version]'22.13') { throw 'Install Node.js 22.13 or newer.' }
    Add-ToolkitPath
    $buckets = @(Invoke-Step 'List Scoop buckets' { (scoop bucket list).Name })
    if ('extras' -notin $buckets) { Invoke-Step 'Add Scoop extras' { scoop bucket add extras } }
    if ('dicklesworthstone' -notin $buckets) { Invoke-Step 'Add CASS Scoop bucket' { scoop bucket add dicklesworthstone https://github.com/Dicklesworthstone/scoop-bucket } }
    $apps = @(Invoke-Step 'List Scoop packages' { (scoop list).Name })
    foreach ($app in @('uv', 'ast-grep', 'extras/easycliproxyapi', 'dicklesworthstone/cass')) {
        $name = ($app -split '/')[-1]
        if ($name -notin $apps -and ($name -eq 'easycliproxyapi' -or -not (Get-Command $name -ErrorAction SilentlyContinue))) {
            Invoke-Step "Install $app" { scoop install $app }
        }
    }
    Add-ToolkitPath
    $npmTools = [ordered]@{ codegraph = '@colbymchenry/codegraph'; qmd = '@tobilu/qmd'; caveman = '@caveman-ai/cli' }
    $packages = @($npmTools.Keys | Where-Object { -not (Get-Command $_ -ErrorAction SilentlyContinue) } | ForEach-Object { $npmTools[$_] })
    if ($packages) { Invoke-Step 'Install npm tools' { npm install -g @packages } }
    Assert-SystemSpace
    if (-not (Get-Command semble -ErrorAction SilentlyContinue)) { Invoke-Step 'Install Semble' { uv tool install semble } }
    Invoke-Step 'Add Semble to PATH' { uv tool update-shell }
    Add-ToolkitPath
    $bin = Join-Path $HOME '.caveman/bin'
    if (-not ((Test-Path (Join-Path $bin 'caveman-engine.exe')) -and (Test-Path (Join-Path $bin 'caveman-proxy.exe')))) {
        Invoke-Step 'Install Caveman Engine' { caveman setup --install }
    }
    $plugins = Invoke-Step 'List OMP plugins' { omp plugin list --json | ConvertFrom-Json }
    if (-not ($plugins.marketplace | Where-Object { $_.name -eq 'ponytail' -or $_.id -eq 'ponytail@ponytail' })) {
        $marketplaces = (Invoke-Step 'List OMP marketplaces' { omp plugin marketplace list --json }) -join "`n"
        if ($marketplaces -notmatch '\bponytail\b') { Invoke-Step 'Add Ponytail marketplace' { omp plugin marketplace add DietrichGebert/ponytail } }
        Invoke-Step 'Install Ponytail Lite' { omp plugin install ponytail@ponytail }
    }
    $astGrep = Invoke-Step 'Read OMP ast-grep setting' { omp config get astGrep.enabled --json | ConvertFrom-Json }
    if (-not $astGrep.value) {
        $ompDir = Invoke-Step 'Locate OMP config' { omp config path }
        $config = Join-Path $ompDir 'config.yml'
        if ((Test-Path -LiteralPath $config) -and -not (Test-Path -LiteralPath "$config.agent-dotfiles.bak")) {
            Copy-Item -LiteralPath $config -Destination "$config.agent-dotfiles.bak"
        }
        Invoke-Step 'Enable OMP ast-grep' { omp config set astGrep.enabled true }
    }
    Invoke-Step 'Exclude Antigravity from CASS' { cass sources agents exclude antigravity --keep-indexed-data }
    Invoke-Step 'Apply toolkit config' { node (Join-Path $shared 'apply-config.mjs') }
    Start-Caveman (Install-CavemanLauncher)
    Start-Ecpa
    $ompDir = if ($env:PI_CODING_AGENT_DIR) { $env:PI_CODING_AGENT_DIR } else { Join-Path $HOME '.omp/agent' }
    if (-not (Test-Path (Join-Path $ompDir 'ecpa.key'))) {
        Write-Host 'In EasyCLIProxyAPI, start the proxy, sign in to your providers, and copy the client key. Leave LAN access off. Do not use its Oh My Pi setup.'
        if (-not $NonInteractive -and -not [Console]::IsInputRedirected) {
            do {
                $key = Read-Host -MaskInput 'Client key (blank to finish later)'
                if (-not $key) { break }
                $key | node (Join-Path $shared 'save-key.mjs')
                $saved = $LASTEXITCODE -eq 0
                Remove-Variable key
            } until ($saved)
        }
    }
    node (Join-Path $shared 'check.mjs')
    exit $LASTEXITCODE
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 1
}
