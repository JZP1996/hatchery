#!/usr/bin/env sh

load_runtime_versions() {
  if [ ! -r "$1" ]; then
    printf 'error: cannot read runtime version manifest: %s\n' "$1" >&2
    return 1
  fi

  unset PYTHON_VERSION NODE_VERSION STARSHIP_VERSION
  . "$1" || return
  if [ -z "${PYTHON_VERSION:-}" ] || [ -z "${NODE_VERSION:-}" ] ||
    [ -z "${STARSHIP_VERSION:-}" ]; then
    printf 'error: %s must define PYTHON_VERSION, NODE_VERSION, and STARSHIP_VERSION\n' "$1" >&2
    return 1
  fi
}
