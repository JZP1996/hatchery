#!/usr/bin/env sh

install_runtimes_with_mise() {
  mise use --global "node@${NODE_VERSION:?load versions.env first}" || return
  current=$(mise settings get idiomatic_version_file_enable_tools 2>/dev/null || printf '[]')
  case "$current" in
    *\"node\"*) ;;
    *) mise settings add idiomatic_version_file_enable_tools node ;;
  esac
}

install_tools_with_mise() {
  mise use --global "starship@${STARSHIP_VERSION:?load versions.env first}"
}
