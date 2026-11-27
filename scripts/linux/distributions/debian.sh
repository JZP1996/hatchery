#!/usr/bin/env sh

set -eu

if [ "${0##*/}" = debian.sh ]; then
  distribution_root=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
  exec "$distribution_root/../bootstrap.sh"
fi

# To source from outside the checkout, set root to the scripts/linux directory.
distribution_root="${root:-./scripts/linux}/distributions"
common_root="$distribution_root/../../common"
. "$common_root/versions.sh"
load_runtime_versions "$distribution_root/../../../versions.env" || return
export PATH="$HOME/.local/bin:$PATH"
. "$common_root/verify.sh"
. "$common_root/uv.sh"
. "$common_root/git.sh"
. "$common_root/mise.sh"

step() {
  printf '\n◆ %s\n' "$1"
}

if ! command -v apt-get >/dev/null 2>&1; then
  installation_failures="${installation_failures}
APT"
  return 0
fi

step 'Installing system packages'
attempt_installation 'APT package index' sudo apt-get update
attempt_installation 'APT system packages' sudo apt-get install -y \
  build-essential \
  ca-certificates \
  curl \
  extrepo \
  fd-find \
  jq \
  ripgrep \
  tree \
  unzip \
  zsh

if ! command -v fd >/dev/null 2>&1 && command -v fdfind >/dev/null 2>&1; then
  mkdir -p "$HOME/.local/bin"
  ln -sfn "$(command -v fdfind)" "$HOME/.local/bin/fd"
fi

if ! git --version >/dev/null 2>&1; then
  step 'Installing Git'
  attempt_installation Git sudo apt-get install -y git
fi
if command -v git >/dev/null 2>&1; then
  print_git_details
fi

if ! command -v chezmoi >/dev/null 2>&1; then
  step 'Installing chezmoi'
  install_chezmoi() {
    installer=$(curl -fsLS https://get.chezmoi.io) || return
    sh -c "$installer" -- -b "$HOME/.local/bin"
  }
  attempt_installation chezmoi install_chezmoi
fi

if ! command -v mise >/dev/null 2>&1; then
  step 'Installing mise'
  attempt_installation 'mise repository' sudo extrepo enable mise
  attempt_installation 'APT package index for mise' sudo apt-get update
  attempt_installation mise sudo apt-get install -y mise
fi

if ! command -v uv >/dev/null 2>&1; then
  step 'Installing uv'
  install_uv() {
    installer=$(curl -LsSf https://astral.sh/uv/install.sh) || return
    printf '%s' "$installer" | env UV_NO_MODIFY_PATH=1 sh
  }
  attempt_installation uv install_uv
fi

if command -v mise >/dev/null 2>&1; then
  step "Installing Starship ($STARSHIP_VERSION) and Node ($NODE_VERSION)"
  attempt_installation Starship install_tools_with_mise
  attempt_installation "Node ($NODE_VERSION)" install_runtimes_with_mise
fi

if command -v uv >/dev/null 2>&1; then
  step "Installing Python $PYTHON_VERSION"
  attempt_installation "Python $PYTHON_VERSION (uv)" install_python_with_uv
  attempt_installation 'uv Python executable directory' add_uv_python_to_path
fi

if command -v git >/dev/null 2>&1 &&
  command -v zsh >/dev/null 2>&1; then
  step 'Installing Zsh tools'
  attempt_installation 'Zsh tools' "$common_root/zsh.sh"
fi
