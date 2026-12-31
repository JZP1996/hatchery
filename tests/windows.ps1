$ErrorActionPreference = "Stop"
$PSNativeCommandUseErrorActionPreference = $true

$root = Split-Path -Parent $PSScriptRoot
$bootstrap = [IO.Path]::Combine($root, "scripts", "windows", "bootstrap.ps1")
$parsed = @{}
$syntaxPassed = 0
$syntaxFailed = 0
foreach ($file in Get-ChildItem -LiteralPath $root -Recurse -Filter "*.ps1" -File) {
    $tokens = $null
    $errors = $null
    $parsed[$file.FullName] = [System.Management.Automation.Language.Parser]::ParseFile(
        $file.FullName, [ref]$tokens, [ref]$errors
    )
    if ($errors.Count -eq 0) {
        $syntaxPassed++
    } else {
        $syntaxFailed++
        Write-Host "  FAIL PowerShell syntax: $($file.FullName)"
        $errors | ForEach-Object { Write-Host $_ }
    }
}
Write-Host "PowerShell syntax: $syntaxPassed passed, $syntaxFailed failed"
if ($syntaxFailed) {
    exit 1
}

# Load only the functions under test, without running Windows installations.
foreach ($name in "Read-RuntimeVersions", "Enable-MiseNodeVersionFile", "Test-UvPython", "Write-PathGuidance", "Install-WinGetPackage") {
    $definition = $parsed[$bootstrap].Find({
        param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
            $node.Name -eq $name
    }, $false)
    Invoke-Expression $definition.Extent.Text
}
$pythonVersion = (Read-RuntimeVersions (Join-Path $root "versions.env")).PYTHON_VERSION

$passed = 0
$failed = 0
function Invoke-Test([string]$Label, [scriptblock]$Test) {
    try {
        & $Test
        Write-Host "  PASS $Label"
        $script:passed++
    } catch {
        Write-Host "  FAIL ${Label}: $_"
        $script:failed++
    }
}

Invoke-Test "Windows reads custom runtime versions and rejects a missing key" {
    $manifest = New-TemporaryFile
    try {
        Set-Content -LiteralPath $manifest.FullName -Value "PYTHON_VERSION=3.12", "NODE_VERSION=22", "STARSHIP_VERSION=1.23.0"
        $selection = Read-RuntimeVersions $manifest.FullName
        if ($selection.PYTHON_VERSION -ne "3.12" -or $selection.NODE_VERSION -ne "22" -or
            $selection.STARSHIP_VERSION -ne "1.23.0") {
            throw "Manifest versions were not read"
        }

        Set-Content -LiteralPath $manifest.FullName -Value "PYTHON_VERSION=3.12", "NODE_VERSION=22"
        try {
            Read-RuntimeVersions $manifest.FullName | Out-Null
        } catch {
            if ($_.Exception.Message -like "*must define STARSHIP_VERSION*") {
                return
            }
            throw
        }
        throw "The incomplete manifest was accepted"
    } finally {
        Remove-Item -LiteralPath $manifest.FullName
    }
}

Invoke-Test "Windows can omit WinGet scope without changing the user default" {
    function winget { $args }
    $font = Install-WinGetPackage "DEVCOM.JetBrainsMonoNerdFont" -Scope ""
    $tool = Install-WinGetPackage "astral-sh.uv" -Force
    if ("--scope" -in $font -or "" -in $font -or ($tool -join " ") -notlike "*--scope user*") {
        throw "Unexpected WinGet arguments: $font; $tool"
    }
}

function Test-MiseSetting([string]$Setting, [int]$ExitCode, [bool]$ExpectAdd) {
    $commands = [System.Collections.Generic.List[string]]::new()
    function mise {
        $commands.Add($args -join " ")
        if ($args[1] -eq "get") {
            $global:LASTEXITCODE = $ExitCode
            $Setting
        }
    }
    Enable-MiseNodeVersionFile
    $expected = @("settings get idiomatic_version_file_enable_tools")
    if ($ExpectAdd) {
        $expected += "settings add idiomatic_version_file_enable_tools node"
    }
    if (($commands -join ";") -ne ($expected -join ";")) {
        throw "Unexpected mise commands: $commands"
    }
}

Invoke-Test "Windows mise handles a failed settings read" { Test-MiseSetting "" 1 $true }
Invoke-Test "Windows mise handles empty settings output" { Test-MiseSetting "" 0 $true }
Invoke-Test "Windows mise handles non-JSON settings output" { Test-MiseSetting "unknown" 0 $true }
Invoke-Test "Windows mise adds Node to an empty JSON array" { Test-MiseSetting '[]' 0 $true }
Invoke-Test "Windows mise adds Node to an existing array" { Test-MiseSetting '["ruby"]' 0 $true }
Invoke-Test "Windows mise leaves an enabled Node version file alone" { Test-MiseSetting '["node"]' 0 $false }

function Test-UvPythonFixture(
    [string]$ManagedPrefix,
    [string]$DefaultPrefix,
    [bool]$Expected,
    [switch]$EmitDiagnostics,
    [switch]$FindFails
) {
    $binDirectory = Join-Path $root "uv-bin"
    $defaultExecutable = Join-Path $binDirectory "python.exe"

    function uv {
        if ($EmitDiagnostics) { Write-Error "mock uv diagnostic" -ErrorAction Continue }
        if ($FindFails) { throw "mock uv lookup failed" }
        "Read-ManagedPrefix"
    }
    function Read-ManagedPrefix {
        if ($EmitDiagnostics) { Write-Error "mock managed Python diagnostic" -ErrorAction Continue }
        $ManagedPrefix
    }
    function Read-DefaultPrefix {
        if ($EmitDiagnostics) { Write-Error "mock default Python diagnostic" -ErrorAction Continue }
        $DefaultPrefix
    }
    function Get-Command {
        [pscustomobject]@{ Source = $defaultExecutable }
        [pscustomobject]@{ Source = Join-Path $root "WindowsApps/python.exe" }
    }
    Set-Alias -Name $defaultExecutable -Value Read-DefaultPrefix

    $result = @(Test-UvPython $binDirectory $pythonVersion 2>&1)
    if ($result.Count -ne 1 -or $result[0] -isnot [bool] -or $result[0] -ne $Expected) {
        throw "Expected only $Expected; got: $result"
    }
}

Invoke-Test "Windows verification accepts matching uv prefixes and suppresses diagnostics" {
    Test-UvPythonFixture "managed-python" "managed-python" $true -EmitDiagnostics
}
Invoke-Test "Windows verification rejects mismatched Python prefixes" {
    Test-UvPythonFixture "managed-python" "system-python" $false
}
Invoke-Test "Windows verification rejects empty Python prefixes" {
    Test-UvPythonFixture "" "" $false
}
Invoke-Test "Windows verification handles failed uv lookup" {
    Test-UvPythonFixture "managed-python" "managed-python" $false -FindFails
}

Invoke-Test "Windows verification rejects a Store stub" {
    $queries = [System.Collections.Generic.List[string]]::new()
    function uv {
        $queries.Add($args -join " ")
        "not-executed"
    }
    function Get-Command {
        $queries.Add("resolve $($args[0])")
        [pscustomobject]@{ Source = Join-Path $root "WindowsApps/python.exe" }
        [pscustomobject]@{ Source = Join-Path $root "uv-bin/python.exe" }
    }
    if (Test-UvPython (Join-Path $root "uv-bin") $pythonVersion) {
        throw "A non-uv Python passed verification"
    }
    if (($queries -join ";") -ne "python find --managed-python $pythonVersion;resolve python.exe") {
        throw "Verification did not check both the managed Python and the default executable"
    }
}

Invoke-Test "Windows guidance prints PATH refresh, uv and mise commands" {
    $guidance = Write-PathGuidance 6>&1 | Out-String
    foreach ($line in "Open a new PowerShell window", '$(uv python dir --bin);$env:Path',
        "mise activate pwsh --shims") {
        if (-not $guidance.Contains($line)) {
            throw "Missing guidance: $line"
        }
    }
}

Write-Host "Windows mocked tests: $passed passed, $failed failed"
exit ([int]($failed -gt 0))
