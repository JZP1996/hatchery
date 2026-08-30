#!/usr/bin/env sh

set -eu

_install_from_repository() {
  repository="$1"
  destination="$2"

  if [ -d "$destination/.git" ]; then
    return
  fi

  if [ -e "$destination" ]; then
    printf 'error: %s exists but is not a Git repository\n' "$destination" >&2
    exit 1
  fi

  git clone --depth 1 "$repository" "$destination"
}

mkdir -p "$HOME/.zsh"

_install_from_repository \
  https://github.com/ohmyzsh/ohmyzsh.git \
  "$HOME/.oh-my-zsh"
_install_from_repository \
  https://github.com/zsh-users/zsh-autosuggestions.git \
  "$HOME/.zsh/zsh-autosuggestions"
_install_from_repository \
  https://github.com/zsh-users/zsh-syntax-highlighting.git \
  "$HOME/.zsh/zsh-syntax-highlighting"

zsh_path=$(command -v zsh)
current_shell=${SHELL:-}
if command -v getent >/dev/null 2>&1; then
  current_shell=$(getent passwd "$(id -un)" | cut -d: -f7)
elif command -v dscl >/dev/null 2>&1; then
  current_shell=$(dscl . -read "/Users/$(id -un)" UserShell | awk '{print $2}')
fi

if [ "$current_shell" != "$zsh_path" ]; then
  chsh -s "$zsh_path"
fi
