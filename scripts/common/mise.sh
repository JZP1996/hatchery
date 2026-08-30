#!/usr/bin/env sh

enable_version_file() {
  tool="$1"
  current=$(mise settings get idiomatic_version_file_enable_tools 2>/dev/null || printf '[]')
  case "$current" in
    *\"$tool\"*) ;;
    *) mise settings add idiomatic_version_file_enable_tools "$tool" ;;
  esac
}

install_runtimes_with_mise() {
  mise use --global node@lts python@3.13 || return
  enable_version_file node || return
  enable_version_file python
}

install_tools_with_mise() {
  mise use --global starship@latest
}
