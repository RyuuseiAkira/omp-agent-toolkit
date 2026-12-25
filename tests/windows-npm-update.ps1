#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../windows/common.ps1"
$root = Join-Path ([System.IO.Path]::GetTempPath()) "toolkit-npm-$([guid]::NewGuid())"
$registryVersions = @{ '@colbymchenry/codegraph' = '1.6.7'; '@tobilu/qmd' = '2.9.0'; '@caveman-ai/cli' = '5.1.0' }

# Keep installed manifests real; substitute only npm registry reads.
function npm {
    if ($args[0] -eq 'view' -and $args[1] -like '*@latest') {
        return ConvertTo-Json $registryVersions[$args[1] -replace '@latest$']
    }
    throw "Unexpected npm invocation: $args"
}

try {
    foreach ($package in $registryVersions.Keys) {
        $dir = Join-Path $root $package
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
        ConvertTo-Json @{ version = $registryVersions[$package] } | Set-Content (Join-Path $dir 'package.json')
    }
    $current = @(Get-ToolkitNpmUpdates $root)
    if ($current.Count -ne 0) { throw "Current packages must not be reinstalled: $current" }
    $registryVersions['@tobilu/qmd'] = '2.9.1'
    $absent = Join-Path $root '@caveman-ai/cli/package.json'
    Remove-Item -LiteralPath $absent
    $needed = @(Get-ToolkitNpmUpdates $root)
    if ($needed.Count -ne 2 -or '@tobilu/qmd@2.9.1' -notin $needed -or '@caveman-ai/cli@5.1.0' -notin $needed) {
        throw "Expected exact targets for only the stale and missing packages: $needed"
    }
    'Windows npm update selection passed'
} finally {
    Remove-Item -LiteralPath $root -Recurse -Force
}
