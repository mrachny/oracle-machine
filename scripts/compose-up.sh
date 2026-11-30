#!/usr/bin/env bash
# Pulls secrets live from Bitwarden Secrets Manager and starts the stack.
# Nothing here is written to disk unencrypted beyond the single access
# token file (root-only, 600) created by secrets-setup.sh.
set -euo pipefail

SECRETS_DIR="/etc/agent-host"
APP_DIR="/opt/agent-host"

export BWS_ACCESS_TOKEN="$(cat "$SECRETS_DIR/bws-access-token")"
PROJECT_ID="$(cat "$SECRETS_DIR/bws-project-id")"

exec bws run --project-id "$PROJECT_ID" -- \
  docker compose -f "$APP_DIR/compose/docker-compose.yml" up -d --build
