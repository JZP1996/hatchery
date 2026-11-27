#!/usr/bin/env sh

set -eu

root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
trap 'exit 1' HUP INT TERM
status=0

find . -name .git -prune -o -type f -name '*.sh' -print > "$scratch/shell-files"

check_shell_files() {
  check_name=$1
  shift
  passed=0
  failed=0
  while IFS= read -r script; do
    if "$@" "$script"; then
      passed=$((passed + 1))
    else
      printf '  FAIL %s: %s\n' "$check_name" "$script" >&2
      failed=$((failed + 1))
    fi
  done < "$scratch/shell-files"
  printf '%s: %s passed, %s failed\n' "$check_name" "$passed" "$failed"
  [ "$failed" -eq 0 ]
}

check_shell_files 'sh -n' sh -n || status=1
if command -v shellcheck >/dev/null 2>&1; then
  # Bootstrap scripts source helpers via their resolved script roots.
  check_shell_files ShellCheck shellcheck -e SC1090,SC1091 || status=1
else
  printf 'SKIP ShellCheck (shellcheck not installed)\n'
fi

sh "$root/tests/bootstrap.sh" "$root" "$scratch/mocks" || status=1

if command -v pwsh >/dev/null 2>&1; then
  pwsh -NoLogo -NoProfile -File "$root/tests/windows.ps1" || status=1
else
  printf 'SKIP PowerShell syntax checks and Windows mocks (pwsh not installed)\n'
fi

exit "$status"
