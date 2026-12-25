#!/usr/bin/env bash
set -euo pipefail

PORT_ALLOCATOR_URL="${MCP_PORT_ALLOCATOR_URL:-http://host.docker.internal:16001/port}"
ROUTE_PROXY_URL="${MCP_ROUTE_PROXY_URL:-http://host.docker.internal:16002}"
TARGET_ID="${MCP_TARGET_ID:-${DEVCONTAINER_NAME:-$(hostname)}}"

if RUNNING_PROCESSES="$(pgrep -af -- '[p]i-tools-mcp.*--http' 2>/dev/null)"; then
    RUNNING_PORT=""
    while IFS= read -r running_process; do
        if [[ "${running_process}" =~ --port([[:space:]]+|=)([0-9]+) ]]; then
            RUNNING_PORT="${BASH_REMATCH[2]}"
            break
        fi
    done <<<"${RUNNING_PROCESSES}"

    if [[ -n "${RUNNING_PORT}" ]]; then
        echo "(*) pi-tools-mcp is already running at http://127.0.0.1:${RUNNING_PORT}; skipping."
    else
        echo "(*) pi-tools-mcp is already running; skipping."
    fi
    exit 0
fi

if ! PORT_RESPONSE="$(curl -fsS --max-time 5 "${PORT_ALLOCATOR_URL}")"; then
    echo "(!) Skipping pi-tools-mcp: port allocator unavailable." >&2
    exit 0
fi

PORT="$(node -pe 'JSON.parse(require("fs").readFileSync(0, "utf8")).port' <<<"${PORT_RESPONSE}")"

setsid --fork pnpx -y pi-tools-mcp --http --host 0.0.0.0 --port "${PORT}" \
    </dev/null >/tmp/pi-tools-mcp.log 2>&1

curl -sS --fail-with-body -X POST "${ROUTE_PROXY_URL}/api/targets" \
    -H 'Content-Type: application/json' \
    -d "{\"id\":\"${TARGET_ID}\",\"url\":\"http://127.0.0.1:${PORT}/mcp\"}"
