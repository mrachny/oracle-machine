#!/usr/bin/env bash
# Re-resolves scripts/agent-egress-allowlist.txt (installed at /etc/agent-host/
# egress-allowlist.txt), loads the IPs into the `agent_allow` ipset, and
# re-asserts the iptables rules that depend on it. Run by agent-egress-refresh.timer
# every 5 minutes, including right after boot (OnBootSec=1min) — this makes the
# whole setup self-healing without relying on iptables-persistent save/restore
# ordering (the ipset must exist before any rule referencing it is (re)applied).
set -euo pipefail

ALLOWLIST="/etc/agent-host/egress-allowlist.txt"
SET_NAME="agent_allow"

ipset create "$SET_NAME" hash:ip timeout 900 -exist

while IFS= read -r host; do
  [ -z "$host" ] && continue
  case "$host" in \#*) continue ;; esac
  for ip in $(getent ahostsv4 "$host" | awk '{print $1}' | sort -u); do
    ipset add "$SET_NAME" "$ip" timeout 900 -exist
  done
done < "$ALLOWLIST"

getent group agent-autonomous >/dev/null || groupadd agent-autonomous

# Must be INSERTED AT THE TOP of OUTPUT, not appended: UFW's own chains (jumped to
# from further down OUTPUT) include an unconditional `ACCEPT ctstate NEW` in
# ufw-track-output — that's how "ufw default allow outgoing" is implemented, and an
# ACCEPT there is terminal, so anything appended after it in OUTPUT is never reached.
#
# Per-user (--uid-owner), not per-group: xt_owner's --gid-owner only checks the
# single GID that created the socket (a process's effective/primary gid), NOT its
# supplementary groups — so matching on the agent-autonomous *group* silently never
# fires for users whose primary group is their own private group (the useradd -m
# default). Enumerate actual members instead.
add_rule() {
  iptables -C OUTPUT "$@" 2>/dev/null || iptables -I OUTPUT 1 "$@"
}
for user in $(getent group agent-autonomous | cut -d: -f4 | tr ',' ' '); do
  add_rule -m owner --uid-owner "$user" -j REJECT
  add_rule -m owner --uid-owner "$user" -m set --match-set agent_allow dst -j ACCEPT
  add_rule -m owner --uid-owner "$user" -m state --state ESTABLISHED,RELATED -j ACCEPT
  add_rule -m owner --uid-owner "$user" -p tcp --dport 53 -j ACCEPT
  add_rule -m owner --uid-owner "$user" -p udp --dport 53 -j ACCEPT
done
