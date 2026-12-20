#!/bin/bash
cd "$(dirname "$0")"

source test-utils.sh

# ------------------------------------------------------------------
# Basic system checks
# ------------------------------------------------------------------
check "non-root-user" id hsl
check "locale" bash -c "locale -a | grep -q C.utf8"
check "timezone" bash -c 'test "$(cat /etc/timezone)" = "Asia/Shanghai" && test "$(date +%z)" = "+0800"'
check "sudo" sudo echo "sudo works."
check "bash" bash --version

# System packages
checkOSPackages "system-packages" curl ca-certificates git sudo

# ------------------------------------------------------------------
# Feature smoke checks
# ------------------------------------------------------------------
check "node" node --version
check "npm" npm --version
check "nvm" bash -c ". /usr/local/share/nvm/nvm.sh && nvm --version"
check "pnpm" pnpm --version
check "gh" gh --version
check "codex" codex --version
check "magpie" magpie --version
check "herdr" herdr --version
check "agy" agy --version
check "agent-browser" agent-browser --version
check "python3" python3 --version
check "pip3" pip3 --version
check "uv" uv --version
check "rustc" rustc --version
check "cargo" cargo --version
check "rustup" rustup --version
check "post-attach-script" test -x /usr/local/share/devcontainer-features/post-attach/post-attach.sh

# ------------------------------------------------------------------
# Cross-feature and final image integration checks
# ------------------------------------------------------------------
count=$(find /usr/local/share/nvm/versions/node -mindepth 1 -maxdepth 1 -type d | wc -l)
checkVersionCount "two-node-versions" "$count" 2
check "default-node-version" bash -c "node --version | grep -q '^v24\.'"
check "python-version" bash -c "python3 --version | grep -q '3\.12'"
check "remote-user-homes" bash -c '
    set -e
    test -z "${CARGO_HOME:-}"
    test -d "${HOME}/.cargo"
    test -d "${HOME}/.codex"
'
check "persistent-volume-links" bash -c '
    set -e
    test "$(readlink "${HOME}/.codex")" = "${HOME}/.sl-config/.codex"
    test "$(readlink "${HOME}/.config/magpie")" = "${HOME}/.sl-config/.config/magpie"
    test "$(readlink "${HOME}/.gemini")" = "${HOME}/.sl-config/.gemini"
    test "$(readlink "${HOME}/.cargo/registry")" = "${HOME}/.sl-cache/.cargo/registry"
'
check "codex-final-config" bash -c '
    set -e
    config="${HOME}/.codex/config.toml"
    test -f "$config"
    grep -Fxq "approval_policy = \"never\"" "$config"
    grep -Fxq "sandbox_mode = \"danger-full-access\"" "$config"
'
check "magpie-lifecycle" bash -c '
    set -e
    test "${MAGPIE_ADDR}" = "127.0.0.1:3426"
    test "$(jq -r ".noUpdatePill" "${HOME}/.config/magpie/settings.json")" = "true"
    test "$(jq -r ".noAutoUpdate" "${HOME}/.config/magpie/settings.json")" = "true"
    test "$(jq -r '\''.providers[] | select(.id == "host") | .preset'\'' "${HOME}/.config/magpie/providers.json")" = "remote-magpie"
    for _ in $(seq 1 50); do
        if magpie healthcheck; then
            exit 0
        fi
        sleep 0.1
    done
    cat /tmp/magpie-serve.log >&2
    exit 1
'
check "antigravity-yolo-config" bash -c '
    set -e
    settings="${HOME}/.gemini/antigravity-cli/settings.json"
    test -f "${settings}"
    test "$(jq -r ".agentMode" "${settings}")" = "accept-edits"
    test "$(jq -r ".toolPermission" "${settings}")" = "always-proceed"
    test "$(jq -r ".artifactReviewPolicy" "${settings}")" = "always-proceed"
'

# ------------------------------------------------------------------
# Report
# ------------------------------------------------------------------
reportResults
