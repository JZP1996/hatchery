#!/usr/bin/env sh

set -eu

step() {
  printf '\n◆ %s\n' "$1"
}

if ! command -v apt-get >/dev/null 2>&1; then
  installation_failures="${installation_failures}
APT"
  return 0
fi

# shellcheck disable=SC2154 # Set by scripts/linux/bootstrap.sh.
distribution_root="$root/distributions"
. "$distribution_root/../../common/git.sh"
. "$distribution_root/../../common/mise.sh"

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

export PATH="$HOME/.local/bin:$PATH"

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
  step 'Installing Starship, Node LTS, and Python 3.13'
  attempt_installation Starship install_tools_with_mise
  attempt_installation 'Node and Python' install_runtimes_with_mise
fi

if command -v git >/dev/null 2>&1 &&
  command -v zsh >/dev/null 2>&1; then
  step 'Installing Zsh tools'
  attempt_installation 'Zsh tools' \
    "$distribution_root/../../common/zsh.sh"
fi
