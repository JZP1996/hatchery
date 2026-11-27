#!/usr/bin/env sh

# Fixture variables are set and used inside each test's subshell.
# shellcheck disable=SC2030,SC2031
set -eu

root=$1
scratch=$2
. "$root/versions.env"
passed=0
failed=0
REAL_GREP=$(command -v grep)
export REAL_GREP
# shellcheck disable=SC2016 # Match the command printed for the user's shell.
local_path_guidance='export PATH="$HOME/.local/bin:$PATH"'

run_test() {
  description=$1
  shift
  if (
    work="$scratch/$((passed + failed + 1))"
    export HOME="$work/home" MOCK_BIN="$work/bin" MOCK_LOG="$work/commands"
    export MOCK_UV_BIN="$work/uv bin" MOCK_PYTHON_VERSION="$PYTHON_VERSION"
    export PATH="$MOCK_BIN:/usr/bin:/bin"
    mkdir -p "$HOME" "$MOCK_BIN" "$MOCK_UV_BIN" || exit 1
    : > "$MOCK_LOG"
    "$@"
  ); then
    printf '  PASS %s\n' "$description"
    passed=$((passed + 1))
  else
    printf '  FAIL %s\n' "$description" >&2
    failed=$((failed + 1))
  fi
}

mise_mock() {
  # shellcheck disable=SC2329 # Called by the sourced mise helper.
  mise() {
    printf 'mise %s\n' "$*" >> "$MOCK_LOG"
    case "$*" in
      'settings get idiomatic_version_file_enable_tools')
        printf '%s\n' "${enabled_tools:-}"
        return "${settings_status:-0}"
        ;;
    esac
  }
  . "$root/scripts/common/mise.sh"
}

mise_only_node_and_starship() {
  mise_mock
  settings_status=1
  install_tools_with_mise && install_runtimes_with_mise &&
    [ "$(cat "$MOCK_LOG")" = "mise use --global starship@$STARSHIP_VERSION
mise use --global node@$NODE_VERSION
mise settings get idiomatic_version_file_enable_tools
mise settings add idiomatic_version_file_enable_tools node" ]
}

mise_node_already_enabled() {
  mise_mock
  enabled_tools='["node","ruby"]'
  install_runtimes_with_mise && ! grep -q '^mise settings add' "$MOCK_LOG"
}

bootstrap_mocks() {
  mkdir -p "$HOME/.oh-my-zsh/.git" "$HOME/.zsh/zsh-autosuggestions/.git" \
    "$HOME/.zsh/zsh-syntax-highlighting/.git" || return
  cat > "$MOCK_BIN/mock" <<'EOF'
#!/usr/bin/env sh
case "${0##*/}:$*" in
  'grep:-qi microsoft /proc/sys/kernel/osrelease') [ "${MOCK_WSL:-}" = true ]; exit ;;
  'grep:'*) exec "$REAL_GREP" "$@" ;;
esac
printf '%s %s\n' "${0##*/}" "$*" >> "$MOCK_LOG"
case "${0##*/}:$*" in
  'uname:-s') printf '%s\n' "${MOCK_OS:-Linux}" ;;
  'id:-u') printf '1000\n' ;;
  'id:-un') printf 'mock-user\n' ;;
  'getent:passwd mock-user') printf 'mock-user:x:1000:1000::%s:%s/zsh\n' "$HOME" "$MOCK_BIN" ;;
  'git:--version') printf 'git version mock\n' ;;
  'git:config --get-all credential.helper') printf 'manager\n' ;;
  'mise:settings get idiomatic_version_file_enable_tools') printf '[]\n' ;;
  'mise:which starship'|'mise:which node') [ "${MOCK_MISE_MISSING:-}" != "$2" ] ;;
  'mise:which '*) exit 1 ;;
  "uv:python install $MOCK_PYTHON_VERSION --default")
    [ "${MOCK_UV_FAILURE:-}" != install ] || exit 1
    ln -sf "$MOCK_BIN/mock" "$MOCK_UV_BIN/python"
    ln -sf "$MOCK_BIN/mock" "$MOCK_UV_BIN/python3"
    ;;
  "uv:python pin --global $MOCK_PYTHON_VERSION") [ "${MOCK_UV_FAILURE:-}" != pin ] ;;
  'uv:python dir --bin') printf '%s\n' "${MOCK_UV_BIN_OUTPUT:-$MOCK_UV_BIN}" ;;
  "uv:python find --managed-python $MOCK_PYTHON_VERSION")
    [ "${MOCK_UV_FAILURE:-}" != find ] || exit 1
    printf '%s\n' "$MOCK_BIN/managed-python"
    ;;
  'uv:'*) exit 1 ;;
  'managed-python:'*) printf '%s\n' "${MOCK_MANAGED_PREFIX-$HOME/managed-python}" ;;
  'python:'*|'python3:'*)
    case "$0" in
      "$MOCK_UV_BIN/"*) printf '%s\n' "${MOCK_ALIAS_PREFIX-$HOME/managed-python}" ;;
      *) printf '%s\n' "$HOME/system-python" ;;
    esac
    ;;
  'brew:list --cask font-jetbrains-mono-nerd-font') [ "${MOCK_FONT_MISSING:-}" != true ] ;;
  'brew:shellenv')
    prefix=${0%/bin/brew}
    printf 'export HOMEBREW_PREFIX="%s"\n' "$prefix"
    printf 'export PATH="%s/bin:%s/sbin:$PATH"\n' "$prefix" "$prefix"
    ;;
  'brew:bundle '*)
    if [ -n "${MOCK_BREW_PREFIX:-}" ]; then
      [ "${HOMEBREW_PREFIX:-}" = "$MOCK_BREW_PREFIX" ] || exit 1
      case ":$PATH:" in
        *":$MOCK_BREW_PREFIX/sbin:"*) ;;
        *) exit 1 ;;
      esac
    fi
    ;;
  'curl:'*)
    # Simulate the Homebrew installer creating its executable in the default prefix.
    printf '%s\n' 'ln -s "$MOCK_BIN/mock" "$MOCK_BREW_PREFIX/bin/brew"'
    ;;
  'powershell.exe:'*) printf 'mock Windows GCM\n' ;;
  'wslpath:-u '*) printf '%s/git-credential-manager.exe\n' "$MOCK_BIN" ;;
esac
EOF
  chmod +x "$MOCK_BIN/mock" || return
  for mock_command in uname id getent git git-credential-manager git-credential-manager.exe \
    powershell.exe wslpath grep chezmoi mise uv zsh rg fd jq tree apt-get sudo brew curl \
    managed-python python python3; do
    ln -s mock "$MOCK_BIN/$mock_command" || return
  done
}

load_uv_helpers() {
  [ -f "$root/scripts/common/uv.sh" ] || return 1
  . "$root/scripts/common/uv.sh"
  . "$root/scripts/common/verify.sh"
}

uv_install_and_pin() {
  bootstrap_mocks && load_uv_helpers && install_python_with_uv &&
    [ "$(cat "$MOCK_LOG")" = "uv python install $PYTHON_VERSION --default
uv python pin --global $PYTHON_VERSION" ]
}

uv_collects_failures() {
  bootstrap_mocks && load_uv_helpers || return
  export MOCK_UV_FAILURE=install
  attempt_installation Python install_python_with_uv
  grep -q '^Python$' <<EOF && ! grep -q '^uv python pin' "$MOCK_LOG"
${installation_failures:-}
EOF
}

verify_tools() {
  bootstrap_mocks && load_uv_helpers && install_python_with_uv && add_uv_python_to_path &&
    verify_unix_tools false false > "$work/output" 2>&1 &&
    grep -Fq "✓ Python $PYTHON_VERSION (uv)" "$work/output" &&
    ! grep -Fq 'mise which python' "$MOCK_LOG"
}

verify_system_python_rejected() {
  bootstrap_mocks && load_uv_helpers && add_uv_python_to_path || return
  command -v python >/dev/null && command -v python3 >/dev/null || return
  ! verify_unix_tools false false > "$work/output" 2>&1 &&
    grep -Fq "✗ Python $PYTHON_VERSION (uv)" "$work/output" &&
    ! grep -Eq '^python3? ' "$MOCK_LOG"
}

verify_wrong_alias_target_rejected() {
  bootstrap_mocks && load_uv_helpers && install_python_with_uv && add_uv_python_to_path || return
  export MOCK_ALIAS_PREFIX="$HOME/system-python"
  ! verify_unix_tools false false > "$work/output" 2>&1 &&
    grep -Fq "✗ Python $PYTHON_VERSION (uv)" "$work/output"
}

verify_trailing_slash_in_uv_bin() {
  bootstrap_mocks && load_uv_helpers && install_python_with_uv || return
  export MOCK_UV_BIN_OUTPUT="$MOCK_UV_BIN/"
  add_uv_python_to_path && [ "${PATH%%:*}" = "$MOCK_UV_BIN" ] && verify_uv_python
}

verify_empty_python_prefix_rejected() {
  bootstrap_mocks && load_uv_helpers && install_python_with_uv && add_uv_python_to_path || return
  export MOCK_MANAGED_PREFIX='' MOCK_ALIAS_PREFIX=''
  ! verify_uv_python && ! grep -Eq '^python3? ' "$MOCK_LOG"
}

verify_missing_managed_python() {
  bootstrap_mocks && load_uv_helpers && install_python_with_uv && add_uv_python_to_path || return
  export MOCK_UV_FAILURE=find
  ! verify_unix_tools false false > "$work/output" 2>&1 &&
    grep -Fq "✗ Python $PYTHON_VERSION (uv)" "$work/output"
}

verify_missing_mise_and_zsh_tool() {
  bootstrap_mocks && load_uv_helpers && install_python_with_uv && add_uv_python_to_path || return
  export MOCK_MISE_MISSING=node
  rmdir "$HOME/.zsh/zsh-autosuggestions/.git" || return
  ! verify_unix_tools false false > "$work/output" 2>&1 &&
    grep -Fq '✗ node' "$work/output" &&
    grep -Fq '✗ zsh-autosuggestions' "$work/output"
}

macos_guidance() {
  bootstrap_mocks || return
  export MOCK_OS=Darwin
  sh "$root/scripts/macos/bootstrap.sh" > "$work/output" 2>&1 &&
    grep -Fq '✓ JetBrains Mono Nerd Font' "$work/output" &&
    grep -Fq "\"$MOCK_BIN/brew\" shellenv)" "$work/output" &&
    grep -Fq "$local_path_guidance" "$work/output" &&
    grep -Fq 'uv python dir --bin' "$work/output" &&
    grep -Fq 'mise activate zsh --shims' "$work/output" &&
    ! grep -Eq '^(brew shellenv|curl )' "$MOCK_LOG" &&
    ! grep -Fq 'brew install chezmoi' "$MOCK_LOG"
}

setup_macos_fixture() {
  bootstrap_mocks || return
  export MOCK_OS=Darwin
  mkdir -p "$work/scripts/macos" && ln -s "$root/scripts/common" "$work/scripts/common"
}

macos_default_homebrew() {
  setup_macos_fixture || return
  export MOCK_BREW_PREFIX="$work/apple-homebrew"
  export MOCK_INTEL_BREW="$work/intel-homebrew"
  unset HOMEBREW_PREFIX
  mkdir -p "$MOCK_BREW_PREFIX/bin" "$MOCK_INTEL_BREW/bin" || return
  ln -s "$root/versions.env" "$work/versions.env" || return
  rm "$MOCK_BIN/brew" || return
  if [ "$1" = existing ]; then
    ln -s "$MOCK_BIN/mock" "$MOCK_BREW_PREFIX/bin/brew" || return
    ln -s "$MOCK_BIN/mock" "$MOCK_INTEL_BREW/bin/brew" || return
  fi

  # Use fixture prefixes instead of touching the host Homebrew installation.
  # shellcheck disable=SC2016
  sed 's|/opt/homebrew/bin/brew|"$MOCK_BREW_PREFIX/bin/brew"|g
       s|/usr/local/bin/brew|"$MOCK_INTEL_BREW/bin/brew"|g' \
    "$root/scripts/macos/bootstrap.sh" > "$work/scripts/macos/bootstrap.sh" || return
  sh "$work/scripts/macos/bootstrap.sh" > "$work/output" 2>&1 &&
    grep -Fxq 'brew shellenv' "$MOCK_LOG" &&
    grep -Fq "\"$MOCK_BREW_PREFIX/bin/brew\" shellenv)" "$work/output" || return

  if [ "$1" = existing ]; then
    ! grep -q '^curl ' "$MOCK_LOG" || return 1
  else
    grep -q '^curl ' "$MOCK_LOG"
  fi
}

macos_custom_versions() {
  setup_macos_fixture && cp "$root/scripts/macos/bootstrap.sh" "$work/scripts/macos/bootstrap.sh" || return
  export MOCK_PYTHON_VERSION=3.12
  printf '%s\n' "PYTHON_VERSION=$MOCK_PYTHON_VERSION" NODE_VERSION=22 STARSHIP_VERSION=1.23.0 \
    > "$work/versions.env" || return
  (cd / && sh "$work/scripts/macos/bootstrap.sh") > "$work/output" 2>&1 &&
    grep -Fxq 'mise use --global starship@1.23.0' "$MOCK_LOG" &&
    grep -Fxq 'mise use --global node@22' "$MOCK_LOG" &&
    grep -Fxq "uv python install $MOCK_PYTHON_VERSION --default" "$MOCK_LOG" &&
    grep -Fxq "uv python pin --global $MOCK_PYTHON_VERSION" "$MOCK_LOG" &&
    grep -Fxq "uv python find --managed-python $MOCK_PYTHON_VERSION" "$MOCK_LOG" &&
    grep -Fq "✓ Python $MOCK_PYTHON_VERSION (uv)" "$work/output"
}

macos_missing_version() {
  setup_macos_fixture && cp "$root/scripts/macos/bootstrap.sh" "$work/scripts/macos/bootstrap.sh" || return
  printf '%s\n' "NODE_VERSION=$NODE_VERSION" "STARSHIP_VERSION=$STARSHIP_VERSION" > "$work/versions.env" || return
  export PYTHON_VERSION
  ! sh "$work/scripts/macos/bootstrap.sh" > "$work/output" 2>&1 &&
    grep -Fq 'must define PYTHON_VERSION' "$work/output" &&
    ! grep -Eq '^(brew|mise|uv) ' "$MOCK_LOG"
}

macos_no_guidance_on_failure() {
  bootstrap_mocks || return
  export MOCK_OS=Darwin MOCK_FONT_MISSING=true
  ! sh "$root/scripts/macos/bootstrap.sh" > "$work/output" 2>&1 &&
    grep -Fq '✗ JetBrains Mono Nerd Font' "$work/output" &&
    ! grep -Fq 'mise activate' "$work/output"
}

debian_guidance() {
  bootstrap_mocks || return
  sh "$root/bootstrap.sh" > "$work/output" 2>&1 &&
    grep -Fq "$local_path_guidance" "$work/output" &&
    grep -Fq 'mise activate zsh --shims' "$work/output" &&
    ! grep -Fq 'shellenv' "$work/output"
}

debian_source() {
  bootstrap_mocks || return
  (cd "$root" && sh -eu -c 'unset root; . ./scripts/linux/distributions/debian.sh') > "$work/output" 2>&1 &&
    grep -Fxq "mise use --global node@$NODE_VERSION" "$MOCK_LOG" &&
    grep -Fxq "uv python pin --global $PYTHON_VERSION" "$MOCK_LOG"
}

debian_pin_failure_no_guidance() {
  bootstrap_mocks || return
  export MOCK_UV_FAILURE=pin
  ! sh "$root/scripts/linux/bootstrap.sh" > "$work/output" 2>&1 &&
    grep -Fq "✗ Installation failed: Python $PYTHON_VERSION (uv)" "$work/output" &&
    ! grep -Fq 'mise activate' "$work/output"
}

wsl_guidance() {
  bootstrap_mocks || return
  export MOCK_WSL=true
  sh "$root/scripts/linux/distributions/debian.sh" > "$work/output" 2>&1 &&
    grep -Fq '✓ Git Credential Manager' "$work/output" &&
    grep -Fq "$local_path_guidance" "$work/output" &&
    grep -Fq 'mise activate zsh --shims' "$work/output"
}

run_test 'mise installs only Starship and Node, handling an unset setting' mise_only_node_and_starship
run_test 'mise leaves an enabled Node version file alone' mise_node_already_enabled
run_test 'uv installs the default Python version from the manifest and pins it globally' uv_install_and_pin
run_test 'uv install failure is collected and does not create a pin' uv_collects_failures
run_test 'verification accepts both uv Python aliases and checks mise tools' verify_tools
run_test 'verification rejects system Python without invoking it' verify_system_python_rejected
run_test 'verification rejects a uv bin alias targeting system Python' verify_wrong_alias_target_rejected
run_test 'verification normalizes a trailing slash in the uv bin directory' verify_trailing_slash_in_uv_bin
run_test 'verification rejects an empty managed Python prefix' verify_empty_python_prefix_rejected
run_test 'verification rejects a missing uv-managed Python installation' verify_missing_managed_python
run_test 'verification rejects missing mise tools and Zsh plugins' verify_missing_mise_and_zsh_tool
run_test 'macOS prints Homebrew, local bin, uv and mise guidance' macos_guidance
run_test 'macOS activates the existing default Homebrew outside PATH' macos_default_homebrew existing
run_test 'macOS activates the default Homebrew after a fresh install' macos_default_homebrew fresh
run_test 'macOS uses versions from the manifest when invoked outside the repository' macos_custom_versions
run_test 'macOS fails before installation when a manifest version is missing' macos_missing_version
run_test 'macOS reports a missing font and suppresses guidance' macos_no_guidance_on_failure

if [ -r /etc/os-release ] && grep -Eq '^ID(_LIKE)?=.*debian' /etc/os-release; then
  run_test 'Debian prints local bin, uv and mise guidance' debian_guidance
  run_test 'Debian loads the manifest when sourced from the checkout' debian_source
  run_test 'Debian collects a failed global Python pin and suppresses guidance' debian_pin_failure_no_guidance
  run_test 'WSL also verifies Git Credential Manager and prints guidance' wsl_guidance
else
  printf '  SKIP Debian/WSL entrypoint tests (requires a Debian-based Linux host)\n'
fi

printf 'Unix mocked tests: %s passed, %s failed\n' "$passed" "$failed"
[ "$failed" -eq 0 ]
