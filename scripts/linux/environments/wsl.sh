#!/usr/bin/env sh

set -eu

if ! command -v powershell.exe >/dev/null 2>&1; then
  printf '%s\n' 'error: Windows interoperability is unavailable in WSL' >&2
  exit 1
fi

find_gcm() {
  # shellcheck disable=SC2016 # PowerShell expands these variables.
  powershell.exe -NoProfile -Command '
    $command = Get-Command git-credential-manager.exe -ErrorAction SilentlyContinue
    if ($command) {
      $command.Source
      exit 0
    }

    $roots = @(
      "$env:ProgramFiles\Git",
      "${env:ProgramFiles(x86)}\Git",
      "$env:ProgramFiles\Git Credential Manager",
      "${env:ProgramFiles(x86)}\Git Credential Manager",
      "$env:LOCALAPPDATA\Programs\Git Credential Manager"
    )
    foreach ($root in $roots) {
      $candidate = Get-ChildItem $root `
        -Filter git-credential-manager.exe `
        -Recurse `
        -ErrorAction SilentlyContinue |
        Select-Object -First 1 -ExpandProperty FullName
      if ($candidate) {
        $candidate
        exit 0
      }
    }

    exit 1
  '
}

if ! gcm_windows_path=$(find_gcm); then
  if ! command -v winget.exe >/dev/null 2>&1; then
    printf '%s\n' \
      'error: Git Credential Manager was not found on Windows' \
      'Install Git for Windows or Git Credential Manager, then retry.' >&2
    exit 1
  fi

  printf '\n◆ Installing Git Credential Manager on Windows\n'
  winget.exe install --id Git.GCM --exact \
    --source winget \
    --scope user \
    --accept-source-agreements \
    --accept-package-agreements \
    --disable-interactivity \
    --force

  if ! gcm_windows_path=$(find_gcm); then
    printf '%s\n' \
      'error: Git Credential Manager is still unavailable after installation' >&2
    exit 1
  fi
fi

if [ -z "$gcm_windows_path" ]; then
  printf '%s\n' \
    'error: Git Credential Manager returned an empty Windows path' >&2
  exit 1
fi

gcm_windows_path=$(printf '%s' "$gcm_windows_path" | tr -d '\r')
gcm_path=$(wslpath -u "$gcm_windows_path")
gcm_link="$HOME/.local/bin/git-credential-manager.exe"

if [ -e "$gcm_link" ] && [ ! -L "$gcm_link" ]; then
  printf 'error: cannot replace existing file: %s\n' "$gcm_link" >&2
  exit 1
fi

mkdir -p "$(dirname -- "$gcm_link")"
ln -sfn "$gcm_path" "$gcm_link"
"$gcm_link" --version
git config --global credential.helper "$gcm_link"

printf '◆ WSL Git uses Windows Git Credential Manager: %s\n' "$gcm_path"
