#!/usr/bin/env bash
# Run this only after `tailscale status` confirms the node is logged in and
# has a 100.x tailnet IP. Restricts SSH (host-level, UFW) to the tailnet's
# CGNAT range only. The matching cloud-level (OCI security list) change is
# applied separately via Terraform.
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Run as root: sudo bash lockdown-ssh.sh" >&2
  exit 1
fi

if ! tailscale status --json | jq -e '.BackendState == "Running"' >/dev/null 2>&1; then
  echo "Tailscale is not in 'Running' state yet — aborting to avoid lockout." >&2
  echo "Run 'sudo tailscale up --ssh' and confirm 'tailscale status' first." >&2
  exit 1
fi

echo "Tailscale confirmed running. Restricting UFW SSH rule to 100.64.0.0/10 (tailnet only)."
ufw delete allow 22/tcp || true
ufw allow in on tailscale0 to any port 22 proto tcp
ufw allow from 100.64.0.0/10 to any port 22 proto tcp
ufw reload
ufw status verbose
