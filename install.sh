#!/usr/bin/env sh

set -eu

repository=https://github.com/JZP1996/hatchery
temporary_directory=$(mktemp -d)
trap 'rm -rf "$temporary_directory"' EXIT HUP INT TERM

archive="$temporary_directory/hatchery.tar.gz"
curl -fsSL "$repository/archive/refs/heads/main.tar.gz" -o "$archive"
tar -xzf "$archive" -C "$temporary_directory"

bootstrap="$temporary_directory/hatchery-main/bootstrap.sh"
if [ ! -f "$bootstrap" ]; then
  printf '%s\n' 'error: bootstrap.sh was not found in the Hatchery archive' >&2
  exit 1
fi

"$bootstrap"
