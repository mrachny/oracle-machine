#!/usr/bin/env bash
# Interactive, one-time: captures just this agent's own Anthropic Console API key
# (the one with its own spend cap) directly into this terminal — never through
# chat/Claude. Use this instead of agent-secrets-setup.sh when the only thing this
# agent needs is its own billing key, with no app-level secrets worth centralizing
# in Bitwarden.
set -euo pipefail

if [ "$(id -u)" -eq 0 ]; then
  echo "Run this as the agent user, not root — e.g.:" >&2
  echo "  sudo -u agent-<project> -i bash $0" >&2
  exit 1
fi

SECRETS_DIR="${HOME}/.secrets"
install -d -m 0700 "$SECRETS_DIR"

read -rsp "Anthropic Console API key for this agent (sk-ant-...): " key
echo
printf '%s' "$key" > "${SECRETS_DIR}/anthropic-api-key"
chmod 600 "${SECRETS_DIR}/anthropic-api-key"
unset key

echo "Stored at ${SECRETS_DIR}/anthropic-api-key (600, readable only by this user)."
