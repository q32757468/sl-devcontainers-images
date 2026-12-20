#!/usr/bin/env bash
set -euo pipefail

PORT_ALLOCATOR_URL="${MCP_PORT_ALLOCATOR_URL:-http://host.docker.internal:16001/port}"
ROUTE_PROXY_URL="${MCP_ROUTE_PROXY_URL:-http://host.docker.internal:16002}"
TARGET_ID="${MCP_TARGET_ID:-${DEVCONTAINER_NAME:-$(hostname)}}"

if pgrep -f -- '[p]i-tools-mcp.*--http' >/dev/null 2>&1; then
    echo "(*) pi-tools-mcp is already running; skipping."
    exit 0
fi

if ! PORT_RESPONSE="$(curl -fsS --max-time 5 "${PORT_ALLOCATOR_URL}")"; then
    echo "(!) Skipping pi-tools-mcp: port allocator unavailable." >&2
    exit 0
fi

PORT="$(node -pe 'JSON.parse(require("fs").readFileSync(0, "utf8")).port' <<<"${PORT_RESPONSE}")"

setsid --fork pnpx -y pi-tools-mcp --http --host 0.0.0.0 --port "${PORT}" \
    </dev/null >/tmp/pi-tools-mcp.log 2>&1

curl -fsS -X POST "${ROUTE_PROXY_URL}/api/targets" \
    -H 'Content-Type: application/json' \
    -d "{\"id\":\"${TARGET_ID}\",\"url\":\"http://127.0.0.1:${PORT}/mcp\"}"
