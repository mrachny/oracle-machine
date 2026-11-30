#!/usr/bin/env bash
# Interactive, one-time credential capture. Run this yourself over SSH
# (sudo bash secrets-setup.sh) — the token is typed directly into this
# terminal and never passes through any other channel.
#
# Prerequisite (done in the Bitwarden web vault, not here):
#   - A Secrets Manager project (e.g. "oracle-agent-host") containing:
#       N8N_ENCRYPTION_KEY, LANGSMITH_API_KEY,
#       LANGGRAPH_POSTGRES_PASSWORD, REDIS_PASSWORD, N8N_HOST
#   - A machine account scoped to that project with an access token.
set -euo pipefail

SECRETS_DIR="/etc/agent-host"

if [ "$(id -u)" -ne 0 ]; then
  echo "Run as root: sudo bash secrets-setup.sh" >&2
  exit 1
fi

install -d -m 0700 "$SECRETS_DIR"

read -rsp "Bitwarden Secrets Manager access token: " token
echo
printf '%s' "$token" > "$SECRETS_DIR/bws-access-token"
chmod 600 "$SECRETS_DIR/bws-access-token"
unset token

read -rp "Bitwarden Secrets Manager project ID: " project_id
printf '%s' "$project_id" > "$SECRETS_DIR/bws-project-id"
chmod 600 "$SECRETS_DIR/bws-project-id"

echo "Stored. Verifying token can reach the project..."
BWS_ACCESS_TOKEN="$(cat "$SECRETS_DIR/bws-access-token")" \
  bws secret list "$project_id" >/dev/null
echo "OK — token is valid and can list secrets in that project."
