#!/usr/bin/env bash
# One-time (idempotent) setup: firewalls ALL outbound traffic from the
# agent-autonomous group (every agent-<project> user provisioned by
# provision-agent-user.sh) down to an explicit domain allowlist. Even if a
# compromised/prompt-injected agent tried to exfiltrate a secret to some
# attacker-controlled host, this blocks the connection at the host firewall —
# defense-in-depth on top of the Claude Code permission profile that already
# denies curl/wget/WebFetch.
#
# The actual ipset population + iptables rules are re-asserted every 5 minutes
# (and at boot) by agent-egress-refresh.timer — see refresh-agent-egress-allowlist.sh
# for why that's self-healing instead of relying on iptables-persistent.
#
# Run as root: sudo bash setup-agent-egress.sh
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Run as root: sudo bash setup-agent-egress.sh" >&2
  exit 1
fi

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
log() { echo -e "\n>>> $*"; }

log "Installing ipset"
command -v ipset >/dev/null 2>&1 || (apt-get update -y && apt-get install -y ipset)

log "Installing the allowlist file and refresh script"
install -d -m 0755 /etc/agent-host
install -m 0644 "${REPO_DIR}/scripts/agent-egress-allowlist.txt" /etc/agent-host/egress-allowlist.txt
install -m 0755 "${REPO_DIR}/scripts/refresh-agent-egress-allowlist.sh" /usr/local/bin/refresh-agent-egress-allowlist.sh

log "Running it once now (creates the ipset + applies the iptables rules immediately)"
/usr/local/bin/refresh-agent-egress-allowlist.sh

log "Installing the refresh timer (every 5 minutes, and 1 min after every boot)"
cat > /etc/systemd/system/agent-egress-refresh.service <<'EOF'
[Unit]
Description=Refresh the agent_allow ipset + iptables rules from egress-allowlist.txt

[Service]
Type=oneshot
ExecStart=/usr/local/bin/refresh-agent-egress-allowlist.sh
EOF
cat > /etc/systemd/system/agent-egress-refresh.timer <<'EOF'
[Unit]
Description=Periodic refresh of the agent-autonomous egress allowlist

[Timer]
OnBootSec=1min
OnUnitActiveSec=5min

[Install]
WantedBy=timers.target
EOF
systemctl daemon-reload
systemctl enable --now agent-egress-refresh.timer

log "Done. Any user in the agent-autonomous group (every agent-<project> user) can now"
echo "only reach: DNS, and the hosts listed in /etc/agent-host/egress-allowlist.txt."
echo "Add a host there (e.g. for a new package registry) and it's live within 5 minutes —"
echo "no firewall rule edits needed. The rules also self-heal every 5 min / on every boot,"
echo "so there's nothing to persist separately."
