#!/usr/bin/env sh

uv_python_bin=

install_python_with_uv() {
  uv python install "${PYTHON_VERSION:?load versions.env first}" --default || return
  uv python pin --global "$PYTHON_VERSION"
}

add_uv_python_to_path() {
  uv_python_bin=$(uv python dir --bin) || return
  [ -n "$uv_python_bin" ] || return 1
  uv_python_bin=${uv_python_bin%/}
  uv_python_bin=${uv_python_bin:-/}
  export PATH="$uv_python_bin:$PATH"
}

verify_uv_python() {
  [ -n "$uv_python_bin" ] || return 1
  managed_python=$(uv python find --managed-python "${PYTHON_VERSION:?load versions.env first}") || return
  python_prefix_code='import sys; print(sys.base_prefix)'
  managed_prefix=$("$managed_python" -I -c "$python_prefix_code") || return
  [ -n "$managed_prefix" ] || return 1

  for python_alias in python python3; do
    [ "$(command -v "$python_alias")" = "${uv_python_bin%/}/$python_alias" ] || return 1
    alias_prefix=$("$python_alias" -I -c "$python_prefix_code") || return
    [ "$alias_prefix" = "$managed_prefix" ] || return 1
  done
}
