$ErrorActionPreference = "Stop"

if ($PSVersionTable.PSVersion -lt [version]"7.3") {
    throw "Run this bootstrap with PowerShell 7.3+ (pwsh)"
}

$PSNativeCommandUseErrorActionPreference = $true

function Write-Step([string]$Message) {
    Write-Host "`n◆ $Message"
}

function Update-ProcessPath {
    $entries = [System.Collections.Generic.List[string]]::new()
    $seen = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase
    )
    foreach ($value in $env:Path,
        [Environment]::GetEnvironmentVariable("Path", "User"),
        [Environment]::GetEnvironmentVariable("Path", "Machine")) {
        foreach ($entry in $value -split [IO.Path]::PathSeparator) {
            if (-not [string]::IsNullOrWhiteSpace($entry) -and $seen.Add($entry)) {
                $entries.Add($entry)
            }
        }
    }
    $env:Path = $entries -join [IO.Path]::PathSeparator
}

function Test-NativeCommand([scriptblock]$Command) {
    $nativeErrorPreference = $PSNativeCommandUseErrorActionPreference
    try {
        $PSNativeCommandUseErrorActionPreference = $false
        & $Command *> $null
        return $LASTEXITCODE -eq 0
    } catch {
        return $false
    } finally {
        $PSNativeCommandUseErrorActionPreference = $nativeErrorPreference
    }
}

function Invoke-InstallationAttempt(
    [string]$Label,
    [scriptblock]$Command
) {
    try {
        & $Command
    } catch {
        $script:installationFailures.Add($Label)
    }
}

if (-not $IsWindows) {
    throw "This bootstrap only supports Windows"
}

if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    throw "Install WinGet first"
}

function Install-WinGetPackage(
    [string]$Id,
    [string]$Scope = "user",
    [switch]$Force
) {
    $arguments = @(
        "install", $Id,
        "--exact",
        "--source", "winget",
        "--scope", $Scope,
        "--accept-source-agreements",
        "--accept-package-agreements",
        "--disable-interactivity"
    )
    if ($Force) {
        $arguments += "--force"
    }
    winget @arguments
}

function Test-WinGetPackage([string]$Id) {
    $nativeErrorPreference = $PSNativeCommandUseErrorActionPreference
    try {
        $PSNativeCommandUseErrorActionPreference = $false
        $installedPackage = winget list --id $Id --exact 2>$null |
            Select-String -SimpleMatch $Id
        return [bool]$installedPackage
    } finally {
        $PSNativeCommandUseErrorActionPreference = $nativeErrorPreference
    }
}

function Get-GitCredentialManager {
    $command = Get-Command git-credential-manager.exe -ErrorAction SilentlyContinue
    if ($command) {
        return $command.Source
    }

    $roots = @(
        (Join-Path $env:ProgramFiles "Git"),
        (Join-Path ${env:ProgramFiles(x86)} "Git"),
        (Join-Path $env:ProgramFiles "Git Credential Manager"),
        (Join-Path ${env:ProgramFiles(x86)} "Git Credential Manager"),
        (Join-Path $env:LOCALAPPDATA "Programs\Git Credential Manager")
    )
    foreach ($root in $roots) {
        $candidate = Get-ChildItem $root `
            -Filter "git-credential-manager.exe" `
            -Recurse `
            -ErrorAction SilentlyContinue |
            Select-Object -First 1 -ExpandProperty FullName
        if ($candidate) {
            return $candidate
        }
    }

    return $null
}

function Test-GitCredentialManagerConfigured {
    $nativeErrorPreference = $PSNativeCommandUseErrorActionPreference
    try {
        $PSNativeCommandUseErrorActionPreference = $false
        $helpers = git config --get-all credential.helper 2>$null
        return [bool]($helpers |
            Select-String -Pattern "(^manager(?:-core)?$|git-credential-manager(?:\.exe)?$)")
    } catch {
        return $false
    } finally {
        $PSNativeCommandUseErrorActionPreference = $nativeErrorPreference
    }
}

function Write-VerificationResult(
    [string]$Label,
    [bool]$Available,
    [switch]$Required
) {
    if ($Available) {
        Write-Host "  ✓ $Label"
    } elseif ($Required) {
        Write-Host "  ✗ $Label (required)" -ForegroundColor Red
        $script:verificationFailed = $true
    } else {
        Write-Host "  ⚠ $Label is unavailable" -ForegroundColor Yellow
    }
}

Write-Step "Installing tools"
$installationFailures = [System.Collections.Generic.List[string]]::new()
Update-ProcessPath

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Invoke-InstallationAttempt Git {
        Install-WinGetPackage "Git.Git" -Force
    }
    Update-ProcessPath
}
if (-not (Get-GitCredentialManager)) {
    Invoke-InstallationAttempt "Git Credential Manager" {
        Install-WinGetPackage "Git.GCM" -Force
    }
}
if (-not (Get-Command chezmoi -ErrorAction SilentlyContinue)) {
    Invoke-InstallationAttempt chezmoi {
        Install-WinGetPackage "twpayne.chezmoi" -Force
    }
}
if (-not (Get-Command mise -ErrorAction SilentlyContinue)) {
    Invoke-InstallationAttempt mise {
        Install-WinGetPackage "jdx.mise" -Force
    }
}
if (-not (Get-Command uv -ErrorAction SilentlyContinue)) {
    Invoke-InstallationAttempt uv {
        Install-WinGetPackage "astral-sh.uv" -Force
    }
}
if (-not (Get-Command rg -ErrorAction SilentlyContinue)) {
    Invoke-InstallationAttempt ripgrep {
        Install-WinGetPackage "BurntSushi.ripgrep.MSVC" -Force
    }
}
if (-not (Get-Command fd -ErrorAction SilentlyContinue)) {
    Invoke-InstallationAttempt fd {
        Install-WinGetPackage "sharkdp.fd" -Force
    }
}
if (-not (Get-Command jq -ErrorAction SilentlyContinue)) {
    Invoke-InstallationAttempt jq {
        Install-WinGetPackage "jqlang.jq" -Force
    }
}
if (-not (Test-WinGetPackage "DEVCOM.JetBrainsMonoNerdFont")) {
    Invoke-InstallationAttempt "JetBrainsMono Nerd Font" {
        Install-WinGetPackage "DEVCOM.JetBrainsMonoNerdFont" -Scope machine
    }
}

Update-ProcessPath

$gitCommand = Get-Command git -ErrorAction SilentlyContinue
if ($gitCommand) {
    Write-Host "◆ Using $(git --version) at $($gitCommand.Source)"
}

$gcm = Get-GitCredentialManager
if ($gcm -and -not (Test-GitCredentialManagerConfigured)) {
    Invoke-InstallationAttempt "Git Credential Manager configuration" {
        & $gcm configure
    }
}

if (Get-Command mise -ErrorAction SilentlyContinue) {
    Write-Step "Installing Starship, Node LTS, and Python 3.13"
    Invoke-InstallationAttempt "Starship, Node, and Python" {
        mise use --global starship@latest node@lts python@3.13

        foreach ($tool in "node", "python") {
            $enabledTools = mise settings get idiomatic_version_file_enable_tools |
                ConvertFrom-Json
            if ($tool -notin $enabledTools) {
                mise settings add idiomatic_version_file_enable_tools $tool
            }
        }
    }
}

Write-Step "Verifying installation"
$verificationFailed = $false
foreach ($label in $installationFailures) {
    Write-Host "  ✗ Installation failed: $label" -ForegroundColor Red
    $verificationFailed = $true
}
Write-VerificationResult "Git" `
    ([bool](Get-Command git -ErrorAction SilentlyContinue)) -Required
Write-VerificationResult "chezmoi" `
    ([bool](Get-Command chezmoi -ErrorAction SilentlyContinue)) -Required
Write-VerificationResult "mise" `
    ([bool](Get-Command mise -ErrorAction SilentlyContinue)) -Required
Write-VerificationResult "uv" `
    ([bool](Get-Command uv -ErrorAction SilentlyContinue)) -Required
Write-VerificationResult "ripgrep" `
    ([bool](Get-Command rg -ErrorAction SilentlyContinue)) -Required
Write-VerificationResult "fd" `
    ([bool](Get-Command fd -ErrorAction SilentlyContinue)) -Required
Write-VerificationResult "jq" `
    ([bool](Get-Command jq -ErrorAction SilentlyContinue)) -Required
Write-VerificationResult "tree" `
    ([bool](Get-Command tree -ErrorAction SilentlyContinue)) -Required
Write-VerificationResult "Git Credential Manager" `
    ([bool](Get-GitCredentialManager)) -Required
Write-VerificationResult "JetBrainsMono Nerd Font" `
    (Test-WinGetPackage "DEVCOM.JetBrainsMonoNerdFont") -Required

if (Get-Command mise -ErrorAction SilentlyContinue) {
    foreach ($tool in "starship", "node", "python") {
        Write-VerificationResult $tool (Test-NativeCommand { mise which $tool }) -Required
    }
} else {
    foreach ($tool in "starship", "node", "python") {
        Write-VerificationResult $tool $false -Required
    }
}

if ($verificationFailed) {
    throw "Required tools are unavailable after installation"
}
