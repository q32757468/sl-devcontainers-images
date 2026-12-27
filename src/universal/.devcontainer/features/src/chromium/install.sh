#!/usr/bin/env bash
set -e

source /usr/local/share/devcontainer-features/utils/utils.sh

echo "(*) Installing Chromium..."

# Install Puppeteer as the remote user without triggering its default browser download.
run_as_remote_user env PUPPETEER_SKIP_DOWNLOAD=true \
    pnpm -y add -g --allow-build=puppeteer puppeteer

# Keep Chrome in Puppeteer's default cache for the remote user.
REMOTE_USER_HOME="$(get_remote_user_home)"
PUPPETEER_CACHE_DIR="${REMOTE_USER_HOME}/.cache/puppeteer"
CHROME_DOWNLOAD_BASE_URL="${PUPPETEER_CHROME_DOWNLOAD_BASE_URL:-${PUPPETEER_DOWNLOAD_BASE_URL:-${CHROMEDOWNLOADBASEURL:-https://cdn.npmmirror.com/binaries/chrome-for-testing}}}"

run_as_remote_user mkdir -p "${PUPPETEER_CACHE_DIR}"
run_as_remote_user env PUPPETEER_CACHE_DIR="${PUPPETEER_CACHE_DIR}" \
    puppeteer browsers install chrome \
        --base-url "${CHROME_DOWNLOAD_BASE_URL}"

# Install only Chromium's system dependencies as root.
pnpx -y playwright install-deps chromium
apt-get clean
rm -rf /var/lib/apt/lists/*

echo "Done!"
