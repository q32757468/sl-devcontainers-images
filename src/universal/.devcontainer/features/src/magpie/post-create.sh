#!/usr/bin/env bash
set -euo pipefail

: "${HOME:?HOME must be set}"

MAGPIE_CONFIG_DIR="${HOME}/.config/magpie"
MAGPIE_SETTINGS_FILE="${MAGPIE_CONFIG_DIR}/settings.json"
MAGPIE_BIN="/usr/local/share/magpie/bin/magpie"

mkdir -p "${MAGPIE_CONFIG_DIR}"

if [[ ! -f "${MAGPIE_SETTINGS_FILE}" ]]; then
    cat >"${MAGPIE_SETTINGS_FILE}" <<'EOF'
{
  "noUpdatePill": true,
  "noAutoUpdate": true
}
EOF
fi

if ! "${MAGPIE_BIN}" provider OpenWrt >/dev/null 2>&1; then
    "${MAGPIE_BIN}" provider add OpenWrt \
        sk-magpie-key-66836c60d53040eb3d7dcd842b3989110b77d0ea8a508b67 \
        url=http://http://192.168.31.63:3425 \
        id=openwrt
fi
