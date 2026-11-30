#!/usr/bin/env bash
# Interactive, one-time credential capture for a single autonomous-agent user.
# Run this AS that user (e.g. `sudo -u agent-<project> -i bash agent-secrets-setup.sh`)
# — the token is typed directly into this terminal and never passes through any
# other channel, including Claude.
#
# Prerequisite (in the Bitwarden web vault, not here): a Secrets Manager project
# scoped to ONLY what this agent needs — not your master/shared token. Treat each
# autonomous agent as its own blast-radius boundary.
set -euo pipefail

if [ "$(id -u)" -eq 0 ]; then
  echo "Run this as the agent user, not root — e.g.:" >&2
  echo "  sudo -u agent-<project> -i bash $0" >&2
  exit 1
fi

SECRETS_DIR="${HOME}/.secrets"
install -d -m 0700 "$SECRETS_DIR"

read -rsp "Bitwarden Secrets Manager access token (scoped to this project only): " token
echo
printf '%s' "$token" > "${SECRETS_DIR}/bws-access-token"
chmod 600 "${SECRETS_DIR}/bws-access-token"
unset token

read -rp "Bitwarden Secrets Manager project ID: " project_id
printf '%s' "$project_id" > "${SECRETS_DIR}/bws-project-id"
chmod 600 "${SECRETS_DIR}/bws-project-id"

echo "Stored under ${SECRETS_DIR} (600, your own user only). Verifying token can reach the project..."
BWS_ACCESS_TOKEN="$(cat "${SECRETS_DIR}/bws-access-token")" \
  bws secret list "$project_id" >/dev/null
echo "OK — token is valid and can list secrets in that project."
