#!/usr/bin/env bash
# Idempotent bootstrap for the agentic-workflow host (Oracle free-tier VM).
# Run as root (sudo bash bootstrap.sh). Safe to re-run — every step checks
# whether it already applied before acting.
set -euo pipefail

BWS_VERSION="2.1.0"
NODE_MAJOR="22"
APP_DIR="/opt/agent-host"
SECRETS_DIR="/etc/agent-host"

log() { echo -e "\n>>> $*"; }

if [ "$(id -u)" -ne 0 ]; then
  echo "Run as root: sudo bash bootstrap.sh" >&2
  exit 1
fi

log "Updating base system"
apt-get update -y
apt-get upgrade -y
apt-get install -y --no-install-recommends \
  ca-certificates curl gnupg jq unzip ufw fail2ban unattended-upgrades \
  apt-transport-https software-properties-common

log "Enabling unattended security upgrades"
dpkg-reconfigure -f noninteractive unattended-upgrades || true

log "Installing Docker Engine + Compose plugin"
if ! command -v docker >/dev/null 2>&1; then
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
  ARCH="$(dpkg --print-architecture)"
  CODENAME="$(. /etc/os-release && echo "$VERSION_CODENAME")"
  echo "deb [arch=${ARCH} signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu ${CODENAME} stable" \
    > /etc/apt/sources.list.d/docker.list
  apt-get update -y
  apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
fi
systemctl enable --now docker

log "Installing Tailscale (not yet joined to a tailnet — run 'tailscale up --ssh' separately)"
if ! command -v tailscale >/dev/null 2>&1; then
  curl -fsSL https://tailscale.com/install.sh | sh
fi

log "Installing Bitwarden Secrets Manager CLI (bws v${BWS_VERSION})"
if ! command -v bws >/dev/null 2>&1 || [ "$(bws --version 2>/dev/null | awk '{print $2}')" != "$BWS_VERSION" ]; then
  TMP="$(mktemp -d)"
  ARCH_TAG="aarch64-unknown-linux-gnu"
  [ "$(uname -m)" = "x86_64" ] && ARCH_TAG="x86_64-unknown-linux-gnu"
  ZIP_NAME="bws-${ARCH_TAG}-${BWS_VERSION}.zip"
  BASE_URL="https://github.com/bitwarden/sdk-sm/releases/download/bws-v${BWS_VERSION}"
  curl -fsSL "${BASE_URL}/${ZIP_NAME}" -o "$TMP/${ZIP_NAME}"
  curl -fsSL "${BASE_URL}/bws-sha256-checksums-${BWS_VERSION}.txt" -o "$TMP/checksums.txt"
  (cd "$TMP" && grep "${ZIP_NAME}" checksums.txt | sha256sum -c -)
  unzip -o "$TMP/${ZIP_NAME}" -d "$TMP"
  install -m 0755 "$TMP/bws" /usr/local/bin/bws
  rm -rf "$TMP"
fi

log "Installing Herdr (agent multiplexer) for the ubuntu user"
if ! sudo -u ubuntu test -x /home/ubuntu/.local/bin/hc; then
  sudo -u ubuntu bash -c 'curl -fsSL https://releases.herdr.dev/core/install.sh | sh'
fi

log "Installing Node.js ${NODE_MAJOR} (system-wide — every agent-* user and project needs this)"
if ! command -v node >/dev/null 2>&1 || [ "$(node --version | cut -d. -f1 | tr -d v)" -lt "$NODE_MAJOR" ]; then
  curl -fsSL "https://deb.nodesource.com/setup_${NODE_MAJOR}.x" | bash -
  apt-get install -y nodejs
fi
corepack enable pnpm 2>/dev/null || true

log "Installing Claude Code CLI (system-wide, so new agent users get it for free)"
if ! command -v claude >/dev/null 2>&1; then
  npm install -g @anthropic-ai/claude-code
fi

log "Installing GitHub CLI (gh) — for agents that need Issues/PRs, not just git over SSH"
if ! command -v gh >/dev/null 2>&1; then
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg -o /etc/apt/keyrings/githubcli.gpg
  chmod a+r /etc/apt/keyrings/githubcli.gpg
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli.gpg] https://cli.github.com/packages stable main" \
    > /etc/apt/sources.list.d/github-cli.list
  apt-get update -y
  apt-get install -y gh
fi

log "Creating application + secrets directories"
mkdir -p "$APP_DIR/compose" "$APP_DIR/langgraph" "$APP_DIR/scripts"
install -d -m 0700 "$SECRETS_DIR"

log "Configuring UFW (default deny incoming)"
ufw default deny incoming
ufw default allow outgoing
if ufw status | grep -q "100.64.0.0/10"; then
  echo "Tailnet-only SSH lockdown (lockdown-ssh.sh) already applied — not reopening 22/tcp to 0.0.0.0/0."
else
  echo "No tailnet lockdown detected yet — allowing 22/tcp from anywhere for now (see lockdown-ssh.sh)."
  ufw allow 22/tcp
fi
ufw --force enable

log "Bootstrap base layer complete."
echo "Next steps:"
echo "  1. sudo tailscale up --ssh    # one-time browser login to join the tailnet"
echo "  2. Lock down UFW/SSH to the tailnet once step 1 is confirmed (separate script)"
echo "  3. sudo bash ${APP_DIR}/scripts/secrets-setup.sh   # paste the Bitwarden access token"
echo "  4. sudo bash ${APP_DIR}/scripts/compose-up.sh      # pulls secrets + starts n8n/LangGraph"
