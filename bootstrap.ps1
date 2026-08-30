$ErrorActionPreference = "Stop"

if ($PSVersionTable.PSVersion -lt [version]"7.3") {
    throw "Run this bootstrap with PowerShell 7.3+ (pwsh)"
}

$PSNativeCommandUseErrorActionPreference = $true

if (-not $IsWindows) {
    throw "This bootstrap only supports Windows"
}

$script = Join-Path $PSScriptRoot "scripts\windows\bootstrap.ps1"
& $script

Write-Host "`n✓ Bootstrap complete"
