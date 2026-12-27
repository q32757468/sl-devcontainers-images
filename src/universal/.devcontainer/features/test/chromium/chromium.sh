#!/usr/bin/env bash

source dev-container-features-test-lib

check "puppeteer" puppeteer --version
check "puppeteer-chrome-for-testing" bash -c '
    chrome_path="$(find "${HOME}/.cache/puppeteer/chrome" -type f -path "*/chrome-linux*/chrome" -perm /111 -print -quit)"
    test -n "${chrome_path}"
    "${chrome_path}" --version | grep -F "Chrome for Testing"
'
check "chromium-launch" bash -c '
    set -e
    chrome_path="$(find "${HOME}/.cache/puppeteer/chrome" -type f -path "*/chrome-linux*/chrome" -perm /111 -print -quit)"
    test -n "${chrome_path}"
    "${chrome_path}" --headless --no-sandbox --disable-dev-shm-usage --dump-dom \
        "data:text/html,<title>Chromium Feature Test</title>" 2>/dev/null |
        grep -F "Chromium Feature Test"
'

reportResults
