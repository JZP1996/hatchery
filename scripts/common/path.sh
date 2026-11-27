#!/usr/bin/env sh

print_unix_path_guidance() {
  printf '\n◆ Run these commands in your current or a new Zsh session:\n'
  if [ "$#" -gt 0 ]; then
    # shellcheck disable=SC2016 # Print a command for the user's shell.
    printf '  eval "$("%s" shellenv)"\n' "$1"
  fi
  # shellcheck disable=SC2016 # Print commands for the user's shell.
  printf '%s\n' \
    '  export PATH="$HOME/.local/bin:$PATH"' \
    '  eval "$(mise activate zsh --shims)"' \
    '  export PATH="$(uv python dir --bin):$PATH"' \
    'For Bash, use mise activate bash --shims instead.'
}
