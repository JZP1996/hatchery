#!/usr/bin/env sh

set -eu

step() {
  printf '\n◆ %s\n' "$1"
}

if [ "$(uname -s)" != "Darwin" ]; then
  printf '%s\n' 'error: this bootstrap only supports macOS' >&2
  exit 1
fi

if [ "$(id -u)" -eq 0 ]; then
  printf '%s\n' \
    'error: do not run this bootstrap as root; run it without sudo' >&2
  exit 1
fi

root=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
. "$root/../common/git.sh"
. "$root/../common/mise.sh"
. "$root/../common/verify.sh"

if ! command -v brew >/dev/null 2>&1; then
  step 'Installing Homebrew'
  install_homebrew() {
    installer=$(
      curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh
    ) || return
    /bin/bash -c "$installer"
  }
  attempt_installation Homebrew install_homebrew

  if [ -x /opt/homebrew/bin/brew ]; then
    eval "$(/opt/homebrew/bin/brew shellenv)"
  elif [ -x /usr/local/bin/brew ]; then
    eval "$(/usr/local/bin/brew shellenv)"
  fi
fi

if command -v brew >/dev/null 2>&1 &&
  ! git --version >/dev/null 2>&1; then
  step 'Installing Git'
  attempt_installation Git brew install git
fi
if command -v git >/dev/null 2>&1; then
  print_git_details
fi

if command -v brew >/dev/null 2>&1; then
  step 'Installing Homebrew packages'
  attempt_installation 'Homebrew packages' \
    brew bundle --file="$root/Brewfile"
fi

if ! command -v chezmoi >/dev/null 2>&1; then
  step 'Installing chezmoi'
  attempt_installation chezmoi brew install chezmoi
fi

if command -v git >/dev/null 2>&1; then
  attempt_installation 'Git Credential Manager configuration' \
    configure_git_credential_manager
fi

if command -v mise >/dev/null 2>&1; then
  step 'Installing Starship, Node LTS, and Python 3.13'
  attempt_installation Starship install_tools_with_mise
  attempt_installation 'Node and Python' install_runtimes_with_mise
fi

if command -v git >/dev/null 2>&1 &&
  command -v zsh >/dev/null 2>&1; then
  step 'Installing Zsh tools'
  attempt_installation 'Zsh tools' "$root/../common/zsh.sh"
fi

verify_unix_tools true true
