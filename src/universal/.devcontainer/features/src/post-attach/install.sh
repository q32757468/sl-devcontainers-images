#!/usr/bin/env bash
set -euo pipefail

source /usr/local/share/devcontainer-features/utils/utils.sh

echo "(*) Installing post-attach scripts..."

install_lifecycle_script post-attach post-attach

echo "Done!"
