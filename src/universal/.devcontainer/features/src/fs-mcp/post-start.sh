#!/usr/bin/env bash
set -euo pipefail

ROUTE_PROXY_URL="${MCP_ROUTE_PROXY_URL:-http://host.docker.internal:16002}"
TARGET_ID="${MCP_TARGET_ID:-${DEVCONTAINER_NAME:-$(hostname)}}"
MCP_PORT=16100

if ! curl -sS --max-time 5 --output /dev/null "${ROUTE_PROXY_URL}" 2>/dev/null; then
    echo "(!) Skipping fs-mcp: route proxy unavailable." >&2
    exit 0
fi

pi-tools-mcp --http --host 0.0.0.0 --port "${MCP_PORT}" --detach --log-file /tmp/pi-tools-mcp.log >/dev/null

neatfrp stop --role client >/dev/null 2>&1 || true
FRP_RESPONSE="$(neatfrp client -s host.docker.internal:16003 -p "${MCP_PORT}" --detach --json)"
FRP_PORT="$(node -pe 'JSON.parse(require("fs").readFileSync(0, "utf8")).proxies[0].remotePort' <<<"${FRP_RESPONSE}")"

curl -sS --fail-with-body --output /tmp/fs-mcp-route-response.log -X POST "${ROUTE_PROXY_URL}/api/targets" \
    -H 'Content-Type: application/json' \
    -d "{\"id\":\"${TARGET_ID}\",\"url\":\"http://127.0.0.1:${FRP_PORT}/mcp\"}"
