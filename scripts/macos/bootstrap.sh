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
export PATH="$HOME/.local/bin:$PATH"
. "$root/../common/git.sh"
. "$root/../common/mise.sh"
. "$root/../common/path.sh"
. "$root/../common/uv.sh"
. "$root/../common/verify.sh"
. "$root/../common/versions.sh"
load_runtime_versions "$root/../../versions.env"

if ! command -v brew >/dev/null 2>&1; then
  find_homebrew() {
    for candidate in /opt/homebrew/bin/brew /usr/local/bin/brew; do
      if [ -x "$candidate" ]; then
        printf '%s\n' "$candidate"
        return
      fi
    done
  }

  brew_executable=$(find_homebrew)
  if [ -z "$brew_executable" ]; then
    step 'Installing Homebrew'
    install_homebrew() {
      installer=$(
        curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh
      ) || return
      /bin/bash -c "$installer"
    }
    attempt_installation Homebrew install_homebrew
    brew_executable=$(find_homebrew)
  fi

  if [ -n "$brew_executable" ]; then
    activate_homebrew() {
      homebrew_shellenv=$("$1" shellenv) || return
      eval "$homebrew_shellenv"
    }
    attempt_installation 'Homebrew shell environment' activate_homebrew "$brew_executable"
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

if command -v git >/dev/null 2>&1; then
  attempt_installation 'Git Credential Manager configuration' \
    configure_git_credential_manager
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
  attempt_installation 'Zsh tools' "$root/../common/zsh.sh"
fi

verify_unix_tools true true
print_unix_path_guidance "$(command -v brew)"
