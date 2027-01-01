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
import { writeFileSync } from "node:fs";

const readyFile = process.argv[2];
const state = { target: null, targetRequests: 0 };

function sendJson(response, status, payload) {
    const body = JSON.stringify(payload);
    response.writeHead(status, {
        "content-type": "application/json",
        "content-length": Buffer.byteLength(body),
    });
    response.end(body);
}

const proxyServer = http.createServer((request, response) => {
    if (request.method === "POST" && request.url === "/api/targets") {
        let body = "";
        request.setEncoding("utf8");
        request.on("data", (chunk) => {
            body += chunk;
        });
        request.on("end", () => {
            state.targetRequests += 1;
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

proxyServer.listen(0, "127.0.0.1", () => {
    writeFileSync(
        readyFile,
        JSON.stringify({ proxyUrl: `http://127.0.0.1:${proxyServer.address().port}` }),
    );
});
EOF

mkdir -p "${work_dir}/bin"
cat >"${work_dir}/bin/neatfrp" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"${NEATFRP_TEST_ARGS_FILE}"
cat <<'JSON'
{"ok":true,"event":"ready","role":"client","proxies":[{"type":"tcp","localHost":"127.0.0.1","localPort":16100,"remotePort":26100}]}
JSON
EOF
chmod +x "${work_dir}/bin/neatfrp"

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

proxy_url="$(node -p 'require(process.argv[1]).proxyUrl' "${work_dir}/ready.json")"
mcp_port=16100
frp_port=26100

check "fs-mcp-script" test -x /usr/local/share/devcontainer-features/fs-mcp/post-start.sh
check "pi-tools-mcp-installed" bash -c 'command -v pi-tools-mcp >/dev/null'
check "neatfrp-installed" bash -c 'command -v neatfrp >/dev/null'
check "automatic-start-skipped" bash -c '! pgrep -f "[p]i-tools-mcp.*--http" >/dev/null'

rm -f -- "${work_dir}/neatfrp-args.log"

if PATH="${work_dir}/bin:${PATH}" \
    NEATFRP_TEST_ARGS_FILE="${work_dir}/neatfrp-args.log" \
    MCP_ROUTE_PROXY_URL="${proxy_url}" \
    DEVCONTAINER_NAME="fs-mcp-test" \
    /usr/local/share/devcontainer-features/fs-mcp/post-start.sh >"${work_dir}/fs-mcp.log" 2>&1; then
    run_status=0
else
    run_status=$?
    cat "${work_dir}/fs-mcp.log" >&2
fi
check "fs-mcp-run" test "${run_status}" -eq 0
check "neatfrp-stop-previous-client" test "$(head -n 1 "${work_dir}/neatfrp-args.log")" = "stop --role client"
check "neatfrp-local-port-and-detach" grep -Fxq \
    "client -s host.docker.internal:16003 -p ${mcp_port} --detach --json" \
    "${work_dir}/neatfrp-args.log"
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
' "${proxy_url}/state" "fs-mcp-test" "http://127.0.0.1:${frp_port}/mcp"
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
check "single-target-registration" node -e '
const [stateUrl] = process.argv.slice(1);
fetch(stateUrl)
    .then((response) => response.json())
    .then((state) => {
        if (state.targetRequests !== 1) {
            console.error(JSON.stringify(state));
            process.exit(1);
        }
    })
    .catch((error) => {
        console.error(error);
        process.exit(1);
    });
' "${proxy_url}/state"

reportResults
