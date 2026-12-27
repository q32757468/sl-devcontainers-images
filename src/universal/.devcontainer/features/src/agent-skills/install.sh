#!/usr/bin/env bash
set -e

source /usr/local/share/devcontainer-features/utils/utils.sh

echo "(*) Installing Agent Skills..."

# Install the agent-browser CLI globally as the remote user.
run_as_remote_user pnpm -y add -g --allow-build=agent-browser agent-browser

# Install the skill in the remote user's home for the same reason.
run_as_remote_user pnpx -y skills add https://github.com/vercel-labs/agent-browser \
    --skill agent-browser -y -g -a codex

# Install the host-browser-connect skill from its directory in the skills repo.
run_as_remote_user pnpx -y skills add \
    https://github.com/q32757468/skills/tree/main/skills/host-browser-connect \
    -y -g -a codex

# Install the md-chat skill from its directory in the skills repository.
run_as_remote_user pnpx -y skills add \
    https://github.com/q32757468/skills/tree/main/skills/md-chat \
    -y -g -a codex

# Install the pi-tools-mcp skill from its directory in the repository.
run_as_remote_user pnpx -y skills add \
    https://github.com/q32757468/pi-tools-mcp/tree/main/skills/pi-tools-mcp \
    -y -g -a codex

echo "Done!"
