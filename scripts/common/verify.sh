#!/usr/bin/env sh

verification_failed=0
installation_failures=

attempt_installation() {
  label="$1"
  shift

  if ! "$@"; then
    installation_failures="${installation_failures}
${label}"
  fi
}

verify_required_command() {
  label="$1"
  command_name="$2"

  if command -v "$command_name" >/dev/null 2>&1; then
    printf '  ✓ %s\n' "$label"
  else
    printf '  ✗ %s (required)\n' "$label" >&2
    verification_failed=1
  fi
}

verify_required_test() {
  label="$1"
  shift

  if "$@" >/dev/null 2>&1; then
    printf '  ✓ %s\n' "$label"
  else
    printf '  ✗ %s (required)\n' "$label" >&2
    verification_failed=1
  fi
}

verify_unix_tools() {
  expect_gcm="$1"
  expect_homebrew="$2"

  verification_failed=0
  printf '\n◆ Verifying installation\n'

  if [ -n "$installation_failures" ]; then
    verification_failed=1
    printf '%s\n' "$installation_failures" |
      while IFS= read -r label; do
        if [ -n "$label" ]; then
          printf '  ✗ Installation failed: %s\n' "$label" >&2
        fi
      done
  fi

  verify_required_command Git git
  verify_required_command chezmoi chezmoi
  verify_required_command mise mise
  verify_required_command uv uv
  verify_required_command Zsh zsh
  verify_required_command ripgrep rg
  verify_required_command fd fd
  verify_required_command jq jq
  verify_required_command tree tree
  verify_required_test 'Oh My Zsh' test -d "$HOME/.oh-my-zsh/.git"
  verify_required_test zsh-autosuggestions test -d "$HOME/.zsh/zsh-autosuggestions/.git"
  verify_required_test zsh-syntax-highlighting test -d "$HOME/.zsh/zsh-syntax-highlighting/.git"

  if [ "$expect_gcm" = true ]; then
    if command -v git-credential-manager >/dev/null 2>&1 ||
      command -v git-credential-manager.exe >/dev/null 2>&1; then
      printf '%s\n' '  ✓ Git Credential Manager'
    else
      printf '%s\n' '  ✗ Git Credential Manager (required)' >&2
      verification_failed=1
    fi
  fi

  if [ "$expect_homebrew" = true ]; then
    verify_required_command Homebrew brew
    verify_required_test 'Homebrew Bash' brew list --formula bash
    verify_required_test Ghostty brew list --cask ghostty
    verify_required_test 'JetBrains Mono Nerd Font' brew list --cask font-jetbrains-mono-nerd-font
  fi

  for tool in starship node; do
    verify_required_test "$tool" mise which "$tool"
  done
  verify_required_test "Python ${PYTHON_VERSION:?load versions.env first} (uv)" verify_uv_python

  [ "$verification_failed" -eq 0 ]
}
