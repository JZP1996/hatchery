$ErrorActionPreference = "Stop"
$PSNativeCommandUseErrorActionPreference = $true

$Repository = "https://github.com/JZP1996/hatchery"
$TemporaryDirectory = Join-Path ([IO.Path]::GetTempPath()) "hatchery-$([guid]::NewGuid())"

try {
    New-Item -ItemType Directory -Path $TemporaryDirectory | Out-Null
    $Archive = Join-Path $TemporaryDirectory "hatchery.zip"
    Invoke-WebRequest "$Repository/archive/refs/heads/main.zip" -OutFile $Archive
    Expand-Archive $Archive -DestinationPath $TemporaryDirectory

    $Bootstrap = Join-Path $TemporaryDirectory "hatchery-main\bootstrap.ps1"
    if (-not (Test-Path -LiteralPath $Bootstrap -PathType Leaf)) {
        throw "bootstrap.ps1 was not found in the Hatchery archive"
    }

    & $Bootstrap
}
finally {
    Remove-Item $TemporaryDirectory -Recurse -Force -ErrorAction SilentlyContinue
}
