$ErrorActionPreference = "Stop"

if ($PSVersionTable.PSVersion -lt [version]"7.3") {
    throw "Run this bootstrap with PowerShell 7.3+ (pwsh)"
}

$PSNativeCommandUseErrorActionPreference = $true

function Write-Step([string]$Message) {
    Write-Host "`n◆ $Message"
}

function Read-RuntimeVersions([string]$Path) {
    $versions = ConvertFrom-StringData ([string](Get-Content -LiteralPath $Path -Raw))
    foreach ($key in "PYTHON_VERSION", "NODE_VERSION", "STARSHIP_VERSION") {
        if ([string]::IsNullOrWhiteSpace($versions[$key])) {
            throw "Runtime version manifest '$Path' must define $key"
        }
    }
    return $versions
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

function Enable-MiseNodeVersionFile {
    $enabledTools = & {
        $PSNativeCommandUseErrorActionPreference = $false
        $setting = mise settings get idiomatic_version_file_enable_tools 2>$null
        if ($LASTEXITCODE -eq 0 -and $setting) {
            try {
                ($setting -join "`n") | ConvertFrom-Json -NoEnumerate -ErrorAction Stop
            } catch {
                # Treat non-JSON output as an unset setting.
            }
        }
    }
    if ($enabledTools -isnot [array] -or "node" -notin $enabledTools) {
        mise settings add idiomatic_version_file_enable_tools node
    }
}

function Test-UvPython([string]$BinDirectory, [string]$PythonVersion) {
    if (-not $BinDirectory) {
        return $false
    }

    try {
        $managedPython = uv python find --managed-python $PythonVersion 2>$null
        $defaultPython = Get-Command python.exe -CommandType Application -ErrorAction Stop |
            Select-Object -First 1
        if ($defaultPython.Source -ne (Join-Path $BinDirectory "python.exe")) {
            return $false
        }

        $prefixCode = 'import sys; print(sys.base_prefix)'
        $managedPrefix = & $managedPython -I -c $prefixCode 2>$null
        if ([string]::IsNullOrWhiteSpace($managedPrefix)) {
            return $false
        }
        $defaultPrefix = & $defaultPython.Source -I -c $prefixCode 2>$null
        return $managedPrefix -eq $defaultPrefix
    } catch {
        return $false
    }
}

function Write-PathGuidance {
    Write-Host "`n◆ Open a new PowerShell window to refresh WinGet's PATH, then run:"
    Write-Host '  (& mise activate pwsh --shims) | Out-String | Invoke-Expression'
    Write-Host '  $env:Path = "$(uv python dir --bin);$env:Path"'
}

if (-not $IsWindows) {
    throw "This bootstrap only supports Windows"
}

if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    throw "Install WinGet first"
}

$versions = Read-RuntimeVersions (Join-Path $PSScriptRoot "../../versions.env")
$pythonVersion = $versions.PYTHON_VERSION
$nodeVersion = $versions.NODE_VERSION
$starshipVersion = $versions.STARSHIP_VERSION

function Install-WinGetPackage(
    [string]$Id,
    [string]$Scope = "user",
    [switch]$Force
) {
    $arguments = @(
        "install", $Id,
        "--exact",
        "--source", "winget",
        "--accept-source-agreements",
        "--accept-package-agreements",
        "--disable-interactivity"
    )
    if ($Scope) {
        $arguments += "--scope", $Scope
    }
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
        # WinGet excludes this installer when either scope is required.
        Install-WinGetPackage "DEVCOM.JetBrainsMonoNerdFont" -Scope ""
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
    Write-Step "Installing Starship ($starshipVersion) and Node ($nodeVersion)"
    Invoke-InstallationAttempt "Starship ($starshipVersion) and Node ($nodeVersion)" {
        mise use --global "starship@$starshipVersion" "node@$nodeVersion"
        Enable-MiseNodeVersionFile
    }
}

$uvPythonBin = $null
if (Get-Command uv -ErrorAction SilentlyContinue) {
    Write-Step "Installing Python $pythonVersion"
    Invoke-InstallationAttempt "Python $pythonVersion (uv)" {
        uv python install $pythonVersion --default
        uv python pin --global $pythonVersion
    }

    $uvPythonBin = Invoke-InstallationAttempt "uv Python executable directory" {
        $directory = uv python dir --bin
        if ([string]::IsNullOrWhiteSpace($directory)) {
            throw "uv did not return a Python executable directory"
        }
        $directory
    }
    if ($uvPythonBin) {
        $env:Path = "$uvPythonBin$([IO.Path]::PathSeparator)$env:Path"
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

foreach ($tool in "starship", "node") {
    Write-VerificationResult $tool (Test-NativeCommand { mise which $tool }) -Required
}
Write-VerificationResult "Python $pythonVersion (uv)" (Test-UvPython $uvPythonBin $pythonVersion) -Required

if ($verificationFailed) {
    throw "Required tools are unavailable after installation"
}

Write-PathGuidance
