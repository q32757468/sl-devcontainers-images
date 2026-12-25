#!/usr/bin/env bash
set -euo pipefail

source /usr/local/share/devcontainer-features/utils/utils.sh

echo "(*) Installing fs-mcp startup script..."

install_lifecycle_script fs-mcp post-start

echo "Done!"
