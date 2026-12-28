#!/usr/bin/env bash
set -euo pipefail

source /usr/local/share/devcontainer-features/utils/utils.sh

echo "(*) Installing fs-mcp startup script..."

run_as_remote_user pnpm add --global --minimum-release-age=0 pi-tools-mcp@latest neatfrp@latest

install_lifecycle_script fs-mcp post-start

echo "Done!"
