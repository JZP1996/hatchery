#!/usr/bin/env sh

set -eu

if [ ! -r /etc/os-release ]; then
  printf '%s\n' 'error: unable to identify the Linux distribution' >&2
  exit 1
fi

if [ "$(id -u)" -eq 0 ]; then
  printf '%s\n' \
    'error: do not run this bootstrap as root; run it without sudo' >&2
  exit 1
fi

root=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
. "$root/../common/path.sh"
. /etc/os-release

if grep -qi microsoft /proc/sys/kernel/osrelease 2>/dev/null; then
  linux_environment=wsl
else
  linux_environment=native
fi

case "${ID:-} ${ID_LIKE:-}" in
  *debian*)
    . "$root/distributions/debian.sh"
    ;;
  *)
    printf 'error: unsupported Linux distribution: %s\n' \
      "${PRETTY_NAME:-unknown}" >&2
    exit 1
    ;;
esac

if [ "$linux_environment" = wsl ]; then
  attempt_installation 'WSL Git Credential Manager' \
    "$root/environments/wsl.sh"
  verify_unix_tools true false
else
  verify_unix_tools false false
fi

print_unix_path_guidance
