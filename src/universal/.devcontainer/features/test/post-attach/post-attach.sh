#!/usr/bin/env bash

source dev-container-features-test-lib

work_dir="$(mktemp -d)"
mock_pid=""

cleanup() {
    pkill -f -- '[p]i-tools-mcp.*--http' 2>/dev/null || true
    if [[ -n "${mock_pid}" ]]; then
        kill "${mock_pid}" 2>/dev/null || true
        wait "${mock_pid}" 2>/dev/null || true
    fi
    rm -rf -- "${work_dir}"
    rm -f -- /tmp/pi-tools-mcp.log
}
trap cleanup EXIT

cat >"${work_dir}/mock.mjs" <<'EOF'
import http from "node:http";
import net from "node:net";
import { writeFileSync } from "node:fs";

const readyFile = process.argv[2];

function listen(server) {
    return new Promise((resolve) => {
        server.listen(0, "127.0.0.1", () => resolve(server.address().port));
    });
}

async function getFreePort() {
    const server = net.createServer();
    await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
    const port = server.address().port;
    await new Promise((resolve) => server.close(resolve));
    return port;
}

function sendJson(response, status, payload) {
    const body = JSON.stringify(payload);
    response.writeHead(status, {
        "content-type": "application/json",
        "content-length": Buffer.byteLength(body),
    });
    response.end(body);
}

const mcpPort = await getFreePort();
const state = { target: null, conflictError: null, allocatorRequests: 0, targetRequests: 0 };

const allocatorServer = http.createServer((request, response) => {
    if (request.method === "GET" && request.url === "/port") {
        state.allocatorRequests += 1;
        sendJson(response, 200, { port: mcpPort });
        return;
    }
    sendJson(response, 404, { error: "not found" });
});

const proxyServer = http.createServer((request, response) => {
    if (request.method === "POST" && request.url === "/__mock/conflict") {
        state.conflictError = `Target url "http://127.0.0.1:${mcpPort}/mcp" is already used by target "stale-container".`;
        sendJson(response, 200, { conflictError: state.conflictError });
        return;
    }
    if (request.method === "POST" && request.url === "/api/targets") {
        let body = "";
        request.setEncoding("utf8");
        request.on("data", (chunk) => {
            body += chunk;
        });
        request.on("end", () => {
            state.targetRequests += 1;
            if (state.conflictError) {
                sendJson(response, 409, { error: state.conflictError });
                return;
            }
            state.target = JSON.parse(body);
            sendJson(response, 201, state.target);
        });
        return;
    }
    if (request.method === "GET" && request.url === "/state") {
        sendJson(response, 200, state);
        return;
    }
    sendJson(response, 404, { error: "not found" });
});

const [allocatorPort, proxyPort] = await Promise.all([
    listen(allocatorServer),
    listen(proxyServer),
]);

writeFileSync(
    readyFile,
    JSON.stringify({
        allocatorUrl: `http://127.0.0.1:${allocatorPort}/port`,
        proxyUrl: `http://127.0.0.1:${proxyPort}`,
        mcpPort,
    }),
);
EOF

node "${work_dir}/mock.mjs" "${work_dir}/ready.json" >"${work_dir}/mock.log" 2>&1 &
mock_pid=$!

for _ in $(seq 1 50); do
    if [[ -f "${work_dir}/ready.json" ]]; then
        break
    fi
    sleep 0.1
done

if [[ ! -f "${work_dir}/ready.json" ]]; then
    cat "${work_dir}/mock.log" >&2
    check "mock-server-ready" false
    reportResults
    exit 1
fi

allocator_url="$(node -p 'require(process.argv[1]).allocatorUrl' "${work_dir}/ready.json")"
proxy_url="$(node -p 'require(process.argv[1]).proxyUrl' "${work_dir}/ready.json")"
mcp_port="$(node -p 'require(process.argv[1]).mcpPort' "${work_dir}/ready.json")"

check "post-attach-script" test -x /usr/local/share/devcontainer-features/post-attach/post-attach.sh
check "automatic-start-skipped" bash -c '! pgrep -f "[p]i-tools-mcp.*--http" >/dev/null'

if MCP_PORT_ALLOCATOR_URL="${allocator_url}" \
    MCP_ROUTE_PROXY_URL="${proxy_url}" \
    /usr/local/share/devcontainer-features/post-attach/post-attach.sh >"${work_dir}/post-attach.log" 2>&1; then
    run_status=0
else
    run_status=$?
    cat "${work_dir}/post-attach.log" >&2
fi
check "post-attach-run" test "${run_status}" -eq 0
check "mcp-route-proxy-target-registered" node -e '
const [stateUrl, targetId, expectedUrl] = process.argv.slice(1);
fetch(stateUrl)
    .then((response) => response.json())
    .then((state) => {
        if (state.target?.id !== targetId || state.target?.url !== expectedUrl) {
            console.error(JSON.stringify(state));
            process.exit(1);
        }
    })
    .catch((error) => {
        console.error(error);
        process.exit(1);
    });
' "${proxy_url}/state" "post-attach-test" "http://127.0.0.1:${mcp_port}/mcp"
check "pi-tools-mcp-health" bash -c '
    for _ in $(seq 1 120); do
        if node -e "
            fetch(process.argv[1], { signal: AbortSignal.timeout(2000) })
                .then((response) => process.exit(response.ok ? 0 : 1))
                .catch(() => process.exit(1));
        " "$1" >/dev/null 2>&1; then
            exit 0
        fi
        sleep 0.5
    done
    cat /tmp/pi-tools-mcp.log >&2
    exit 1
' _ "http://127.0.0.1:${mcp_port}/health"
check "single-start-and-registration" node -e '
const [stateUrl] = process.argv.slice(1);
fetch(stateUrl)
    .then((response) => response.json())
    .then((state) => {
        if (state.allocatorRequests !== 1 || state.targetRequests !== 1) {
            console.error(JSON.stringify(state));
            process.exit(1);
        }
    })
    .catch((error) => {
        console.error(error);
        process.exit(1);
    });
' "${proxy_url}/state"

if MCP_PORT_ALLOCATOR_URL="${allocator_url}" \
    MCP_ROUTE_PROXY_URL="${proxy_url}" \
    /usr/local/share/devcontainer-features/post-attach/post-attach.sh >"${work_dir}/post-attach-rerun.log" 2>&1; then
    rerun_status=0
else
    rerun_status=$?
    cat "${work_dir}/post-attach-rerun.log" >&2
fi
check "post-attach-rerun" test "${rerun_status}" -eq 0
check "already-running-skip-message" grep -Fxq \
    "(*) pi-tools-mcp is already running at http://127.0.0.1:${mcp_port}; skipping." \
    "${work_dir}/post-attach-rerun.log"
check "already-running-skipped" node -e '
const [stateUrl] = process.argv.slice(1);
fetch(stateUrl)
    .then((response) => response.json())
    .then((state) => {
        if (state.allocatorRequests !== 1 || state.targetRequests !== 1) {
            console.error(JSON.stringify(state));
            process.exit(1);
        }
    })
    .catch((error) => {
        console.error(error);
        process.exit(1);
    });
' "${proxy_url}/state"

pkill -f -- '[p]i-tools-mcp.*--http' 2>/dev/null || true
for _ in $(seq 1 50); do
    if ! pgrep -f -- '[p]i-tools-mcp.*--http' >/dev/null 2>&1; then
        break
    fi
    sleep 0.1
done

curl -fsS -X POST "${proxy_url}/__mock/conflict" >/dev/null

if MCP_PORT_ALLOCATOR_URL="${allocator_url}" \
    MCP_ROUTE_PROXY_URL="${proxy_url}" \
    /usr/local/share/devcontainer-features/post-attach/post-attach.sh >"${work_dir}/post-attach-conflict.log" 2>&1; then
    conflict_status=0
else
    conflict_status=$?
fi
check "conflict-registration-failed" test "${conflict_status}" -eq 22
check "conflict-error-message" grep -Fq \
    "Target url \\\"http://127.0.0.1:${mcp_port}/mcp\\\" is already used by target \\\"stale-container\\\"." \
    "${work_dir}/post-attach-conflict.log"
check "conflict-no-target-change" node -e '
const [stateUrl, targetId] = process.argv.slice(1);
fetch(stateUrl)
    .then((response) => response.json())
    .then((state) => {
        if (state.target?.id !== targetId || state.targetRequests !== 2) {
            console.error(JSON.stringify(state));
            process.exit(1);
        }
    })
    .catch((error) => {
        console.error(error);
        process.exit(1);
    });
' "${proxy_url}/state" "post-attach-test"

reportResults
