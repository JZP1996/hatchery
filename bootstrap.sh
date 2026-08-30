#!/usr/bin/env sh

set -eu

if [ "$#" -ne 0 ]; then
  printf 'usage: %s\n' "$0" >&2
  exit 2
fi

if [ "$(id -u)" -eq 0 ]; then
  printf '%s\n' \
    'error: do not run this bootstrap as root; run it without sudo' >&2
  exit 1
fi

root=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"

case "$(uname -s)" in
  Darwin)
    "$root/scripts/macos/bootstrap.sh"
    ;;
  Linux)
    "$root/scripts/linux/bootstrap.sh"
    ;;
  *)
    printf '%s\n' 'error: use bootstrap.ps1 on Windows' >&2
    exit 1
    ;;
esac

printf '\n✓ Bootstrap complete\n'
