# Hatchery

Personal workstation bootstrap for macOS, Debian-based Linux/WSL, and Windows.

## Install

Download and run the current `main` archive:

```sh
installer=$(mktemp)
curl -fsSL https://raw.githubusercontent.com/JZP1996/hatchery/main/install.sh -o "$installer" &&
  sh "$installer"
rm -f "$installer"
```

```powershell
$installer = Join-Path ([IO.Path]::GetTempPath()) "hatchery-install.ps1"
try {
    Invoke-WebRequest https://raw.githubusercontent.com/JZP1996/hatchery/main/install.ps1 -OutFile $installer
    & $installer
} finally {
    Remove-Item $installer -Force -ErrorAction SilentlyContinue
}
```

From a clone, run `./bootstrap.sh` or `.\bootstrap.ps1`.

Do not run the Unix bootstrap as root. Windows requires PowerShell 7.3+ and WinGet.
