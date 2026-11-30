#!/usr/bin/env bash
# Provisions an isolated, resource-capped Linux user for one continuously-running
# autonomous Claude Code agent. Run as root (sudo bash provision-agent-user.sh <project>).
# Idempotent — safe to re-run.
#
# What this buys you:
#   - A dedicated non-login-shared user, so a compromised/misbehaving agent can't
#     read other projects, your SSH keys, or the shared Bitwarden token.
#   - A systemd slice CPU/memory cap, so a runaway subagent fork loop can't starve
#     the box (or the other agents on it).
#   - A per-project Claude Code permission profile (scripts/templates/agent-settings.json)
#     that denies reading secrets/.ssh and denies raw network tools (curl/wget/WebFetch),
#     so the model can't exfiltrate anything even if it tried.
#   - Membership in the `agent-autonomous` group, which scripts/setup-agent-egress.sh
#     uses to firewall this user's outbound traffic to an explicit allowlist.
#
# This does NOT fetch or store any secret — that's scripts/agent-secrets-setup.sh,
# and it's run interactively by you as the new user, never through Claude.
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Run as root: sudo bash provision-agent-user.sh <project-name>" >&2
  exit 1
fi

PROJECT="${1:-}"
if [ -z "$PROJECT" ] || ! [[ "$PROJECT" =~ ^[a-z0-9][a-z0-9_-]*$ ]]; then
  echo "Usage: sudo bash provision-agent-user.sh <project-name>" >&2
  echo "  <project-name> must be lowercase alnum/dash/underscore (used as part of a username)." >&2
  exit 1
fi

AGENT_USER="agent-${PROJECT}"
AGENT_HOME="/home/${AGENT_USER}"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

log() { echo -e "\n>>> $*"; }

log "Ensuring the agent-autonomous group exists (used for egress firewalling)"
getent group agent-autonomous >/dev/null || groupadd agent-autonomous

log "Creating user ${AGENT_USER} (no sudo, no interactive login password)"
if ! id -u "$AGENT_USER" >/dev/null 2>&1; then
  useradd -m -s /bin/bash -G agent-autonomous "$AGENT_USER"
  passwd -l "$AGENT_USER" >/dev/null
fi
AGENT_UID="$(id -u "$AGENT_USER")"

log "Capping ${AGENT_USER}'s systemd user slice (CPU 200%, RAM 4G) so it can't starve the host"
SLICE_DIR="/etc/systemd/system/user-${AGENT_UID}.slice.d"
mkdir -p "$SLICE_DIR"
cat > "${SLICE_DIR}/limits.conf" <<'EOF'
[Slice]
CPUQuota=200%
MemoryMax=4G
MemorySwapMax=0
TasksMax=512
EOF
systemctl daemon-reload

log "Creating ~/projects/${PROJECT} and the Claude Code permission profile"
PROJECT_DIR="${AGENT_HOME}/projects/${PROJECT}"
install -d -m 0755 -o "$AGENT_USER" -g "$AGENT_USER" "${AGENT_HOME}/projects"
install -d -m 0755 -o "$AGENT_USER" -g "$AGENT_USER" "$PROJECT_DIR"
install -d -m 0755 -o "$AGENT_USER" -g "$AGENT_USER" "${PROJECT_DIR}/.claude"
install -m 0644 -o "$AGENT_USER" -g "$AGENT_USER" \
  "${REPO_DIR}/scripts/templates/agent-settings.json" "${PROJECT_DIR}/.claude/settings.json"

log "Creating ~/.secrets (this user's own, 700 — nothing shared with other agents)"
install -d -m 0700 -o "$AGENT_USER" -g "$AGENT_USER" "${AGENT_HOME}/.secrets"

log "Installing the start wrapper (~/bin/start.sh): loads whichever secrets are set up, then execs claude"
install -d -m 0755 -o "$AGENT_USER" -g "$AGENT_USER" "${AGENT_HOME}/bin"
cat > "${AGENT_HOME}/bin/start.sh" <<EOF
#!/usr/bin/env bash
# Run this inside a Herdr pane, as ${AGENT_USER} (sudo -u ${AGENT_USER} -i ~/bin/start.sh).
set -euo pipefail
SECRETS_DIR="\${HOME}/.secrets"
cd "${PROJECT_DIR}"

if [ -f "\${SECRETS_DIR}/bws-access-token" ]; then
  # App-level secrets worth centralizing in Bitwarden (agent-secrets-setup.sh) —
  # bws injects every secret in that project as env vars, ANTHROPIC_API_KEY included.
  export BWS_ACCESS_TOKEN="\$(cat "\${SECRETS_DIR}/bws-access-token")"
  PROJECT_ID="\$(cat "\${SECRETS_DIR}/bws-project-id")"
  exec bws run --project-id "\$PROJECT_ID" -- claude
elif [ -f "\${SECRETS_DIR}/anthropic-api-key" ]; then
  # Nothing else to centralize — just this agent's own Console API key
  # (agent-apikey-setup.sh).
  export ANTHROPIC_API_KEY="\$(cat "\${SECRETS_DIR}/anthropic-api-key")"
  exec claude
else
  echo "No secrets set up yet — run agent-apikey-setup.sh (just this agent's API key)" >&2
  echo "or agent-secrets-setup.sh (a scoped Bitwarden project) first." >&2
  exit 1
fi
EOF
chmod 0755 "${AGENT_HOME}/bin/start.sh"
chown "$AGENT_USER":"$AGENT_USER" "${AGENT_HOME}/bin/start.sh"

log "Done. Remaining steps (yours, not automated):"
echo "  1. Clone the repo as this user:"
echo "       sudo -u ${AGENT_USER} -i git clone git@github.com:<you>/${PROJECT}.git ${PROJECT_DIR}"
echo "     (the dir already exists with .claude/settings.json in it — clone into it, don't overwrite)"
echo "  2. Create a Bitwarden Secrets Manager project scoped to ONLY this project's secrets,"
echo "     with its own machine account/token (not your master token)."
echo "  3. sudo -u ${AGENT_USER} -i bash ${REPO_DIR}/scripts/agent-secrets-setup.sh"
echo "     (captures that scoped token directly in your terminal — never through chat)"
echo "  4. Review/extend ${PROJECT_DIR}/.claude/settings.json 'allow' list for whatever"
echo "     build/test commands this project actually needs (it starts deliberately narrow)."
echo "  5. sudo bash ${REPO_DIR}/scripts/setup-agent-egress.sh   # once, covers all agent-* users"
echo "  6. In a Herdr pane: sudo -u ${AGENT_USER} -i ~/bin/start.sh"
