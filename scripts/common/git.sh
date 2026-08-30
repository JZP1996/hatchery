#!/usr/bin/env sh

print_git_details() {
  printf '◆ Using %s at %s\n' "$(git --version)" "$(command -v git)"
}

git_credential_manager_configured() {
  git config --get-all credential.helper 2>/dev/null |
    grep -Eq '(^manager(-core)?$|git-credential-manager(\.exe)?$)'
}

configure_git_credential_manager() {
  if command -v git-credential-manager >/dev/null 2>&1 &&
    ! git_credential_manager_configured; then
    git-credential-manager configure
  fi
}
