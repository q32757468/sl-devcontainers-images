#!/usr/bin/env bash
set -euo pipefail

: "${HOME:?HOME must be set}"

MAGPIE_CONFIG_DIR="${HOME}/.config/magpie"
MAGPIE_SETTINGS_FILE="${MAGPIE_CONFIG_DIR}/settings.json"

mkdir -p "${MAGPIE_CONFIG_DIR}"

if [[ ! -f "${MAGPIE_SETTINGS_FILE}" ]]; then
    cat >"${MAGPIE_SETTINGS_FILE}" <<'EOF'
{
  "noUpdatePill": true,
  "noAutoUpdate": true
}
EOF
fi
