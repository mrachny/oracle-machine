# Agent host — a free Oracle Cloud VM for Claude Code

Turns one VM on Oracle Cloud's **Always Free** tier into a locked-down host for
Claude Code: reachable only over Tailscale (or an IP allow-list if you skip
that), with secrets pulled live from Bitwarden Secrets Manager instead of
sitting in plaintext files — and, if you want it, a bundled n8n + self-hosted
LangGraph Platform stack alongside it. Provisioned with Terraform, so the
whole thing is reproducible and destroyable on command.

**New to this repo?** Start with the interactive setup guide —
[`docs/setup-guide.html`](docs/setup-guide.html) (open it in any browser,
no install needed). It walks through every step below with copy-paste
commands, a progress tracker, and a choice of secrets manager / VPN that
reshapes the instructions to match. Everything in this README is the same
material in plain Markdown, for reading straight on GitHub or without
opening another file.

## What you end up with

- One VM, under your own Oracle Cloud account, costing **$0** as long as you
  stay within the Always Free shapes this repo uses (see
  [Staying on Always Free](#staying-on-oracles-always-free-tier) below).
- SSH reachable only over your Tailscale tailnet (or, if you skip the VPN,
  only from one IP you choose) — never open to the public internet.
- Claude Code CLI installed and ready to log in, either interactively or as
  one or more isolated, resource-capped **autonomous agent** users, each with
  its own narrow permissions, its own secret, and firewalled outbound traffic.
- Optionally, n8n (visual workflows) and a self-hosted LangGraph Platform API
  running next to it — disabled by default, one command to turn on.

## Before you start (prerequisites)

Register the Oracle account **first** — your home region is picked at
signup and can never be changed afterward, and everything Always Free only
runs in that one region.

| Need | Get it from |
|---|---|
| Oracle Cloud "Always Free" account | [oracle.com/cloud/free](https://www.oracle.com/cloud/free/) — needs a phone number and a card for identity verification (a temporary hold, not a charge) |
| GitHub account | [github.com](https://github.com/signup) — to get a copy of this repo |
| Anthropic Console account | [console.anthropic.com](https://console.anthropic.com/) — an API key, or log Claude Code into a Claude.ai subscription instead |
| *Optional:* Bitwarden account | [bitwarden.com](https://bitwarden.com/) — only if you want Secrets Manager instead of a flat key file or doing it by hand |
| *Optional:* Tailscale account | [tailscale.com](https://tailscale.com/) — only if you want a VPN instead of an IP allow-list |
| *Optional:* LangSmith account | [smith.langchain.com](https://smith.langchain.com/) — only if you'll turn on the n8n/LangGraph stack |

Local tools (on your own computer, not the VM):

- `git` and an SSH client (`ssh-keygen`) — preinstalled on macOS/Linux; use
  Git Bash or WSL on Windows.
- [Terraform](https://developer.hashicorp.com/terraform/install) ≥ 1.9.0.
- [OCI CLI](https://docs.oracle.com/iaas/Content/API/SDKDocs/cliinstall.htm).

## Manual walkthrough (no browser guide needed)

The same 13 steps as the interactive guide, as plain commands. Replace every
`<placeholder>` with your own value — none of the examples below are secrets,
they're just illustrative.

**1. Get the repo and your own SSH key**
```sh
git clone <the-repo-url-you-were-given> oracle-machine && cd oracle-machine
ssh-keygen -t ed25519 -f ~/.ssh/oracle_agent_host -C "you@example.com"
cp ~/.ssh/oracle_agent_host.pub terraform/files/ssh_authorized_key.pub
```
`terraform/files/ssh_authorized_key.pub` ships with whoever shared this
repo's own key — overwrite it, or they'll have SSH access to your VM instead
of you.

**2. Authenticate the OCI CLI and collect your account details**
```sh
oci session authenticate            # browser login; pick your home region
cat ~/.oci/config                   # profile name, region=, tenancy= (your compartment OCID)
oci iam availability-domain list --compartment-id <your-tenancy-ocid>
oci compute image list --compartment-id <your-tenancy-ocid> \
  --operating-system "Canonical Ubuntu" --operating-system-version "24.04" \
  --shape "VM.Standard.A1.Flex" --sort-by TIMECREATED --sort-order DESC \
  --query "data[0].id" --raw-output
```

**3. Fill in Terraform values**
```sh
cd terraform
cp terraform.tfvars.example terraform.tfvars
# edit terraform.tfvars: oci_profile, region, compartment_ocid
# edit instance.tf: availability_domain and source_id (from step 2 — these
# two aren't exposed as variables, so edit the file directly)
```
Also edit `network.tf`'s TCP/22 ingress rule: it ships set to the Tailscale
CGNAT range (`100.64.0.0/10`), which is the *locked-down* end state, not a
safe starting point — change `source` to your own current public IP
(`curl -4 ifconfig.me`) for now, or you won't be able to SSH in at all.

**4. Provision and log in**
```sh
terraform init && terraform plan && terraform apply
terraform output instance_public_ip
ssh -i ~/.ssh/oracle_agent_host ubuntu@<instance_public_ip>
```
If `apply` fails with "Out of host capacity," that's Always Free ARM demand,
not your config — just retry.

**5. Bootstrap the host**
```sh
sudo git clone <the-same-repo-url> /opt/agent-host
cd /opt/agent-host
sudo bash scripts/bootstrap.sh
```
Idempotent — installs Docker, Tailscale, the `bws` CLI, Herdr, Node 22,
Claude Code, `gh`, and UFW. Safe to re-run any time.

**6. Secure remote access — pick one**

*Tailscale:*
```sh
sudo tailscale up --ssh
tailscale status                      # confirm Running
sudo bash scripts/lockdown-ssh.sh      # restricts UFW (host) to the tailnet
```
Then, on your own computer, edit `network.tf` again — swap the TCP/22
`source` from your IP to `"100.64.0.0/10"` — and `terraform apply`, to
tighten the **cloud** firewall (OCI security list) to match. Both layers
have to change; UFW alone isn't enough. Test the tailnet address in a second
terminal before closing your IP-based SSH session.

*Skip the VPN:*
```sh
sudo ufw delete allow 22/tcp
sudo ufw allow from <your-ip>/32 to any port 22 proto tcp
sudo ufw reload
```
`network.tf` already matches from step 3 — nothing further to change unless
your IP changes later (update both UFW and `network.tf`, then re-apply).

**7. Secrets — pick one**

*Bitwarden Secrets Manager:* create an org → enable Secrets Manager → a
project with `N8N_ENCRYPTION_KEY`, `N8N_HOST`, `LANGSMITH_API_KEY`,
`LANGGRAPH_POSTGRES_PASSWORD`, `REDIS_PASSWORD`, `ANTHROPIC_API_KEY` → a
machine account + access token, then:
```sh
sudo bash scripts/secrets-setup.sh    # paste the token + project ID
```

*Flat API-key file* (Claude Code only, not the optional stack):
```sh
export ANTHROPIC_API_KEY="sk-ant-..."
```

*Skip:* export env vars by hand wherever a script would otherwise need one.

**8. Claude Code**
```sh
claude     # first run: follow the login URL it prints, or it picks up ANTHROPIC_API_KEY
```

**9. Optional — autonomous agents** (one Claude Code agent per project,
running unattended, isolated from everything else):
```sh
sudo bash scripts/provision-agent-user.sh <project-name>
sudo -u agent-<project-name> -i git clone <project-repo-url> ~/projects/<project-name>
sudo -u agent-<project-name> -i bash /opt/agent-host/scripts/agent-secrets-setup.sh   # or agent-apikey-setup.sh
sudo bash /opt/agent-host/scripts/setup-agent-egress.sh      # once, covers every agent-* user
sudo -u agent-<project-name> -i ~/bin/start.sh               # inside a Herdr pane
```

**10. Optional — n8n + LangGraph stack** (needs the Bitwarden path above):
```sh
sudo bash scripts/compose-up.sh                 # start once, foreground
sudo systemctl enable --now agent-host          # survive reboots
```

Full explanations, "where to get this" links, and the Tailscale/skip and
Bitwarden/API-key/skip branches side by side are in
[`docs/setup-guide.html`](docs/setup-guide.html).

## Staying on Oracle's Always Free tier

Nothing here should ever bill you, as long as you don't add resources
beyond what's in `terraform/` by default:

- **Compute** — two separate free pools: up to 4 Ampere A1 OCPUs / 24 GB RAM
  total (`VM.Standard.A1.Flex`, what `instance.tf` provisions by default —
  can be one VM or split across several, but 4/24 is the ceiling), **and**
  up to 2 `VM.Standard.E2.1.Micro` (AMD) instances, independently. You can
  run both pools at once without conflict.
- **Boot/block storage** — 200 GB total, free. `instance.tf`'s default
  `boot_volume_size_in_gbs = 200` already uses the *entire* allowance on one
  volume — adding any other volume will bill unless you shrink this one first.
- **Networking** (VCN, subnet, internet gateway, route table, security list)
  — always free, no practical limit for a setup like this.
- One Always Free account per person; pick your home region carefully at
  signup, since Always Free resources only run there and it can't change.

`terraform plan` showing unexpected new resources before you `apply` is
your cue to check you haven't drifted from the free shapes above.

## Cleaning up

```sh
cd terraform
terraform destroy          # removes the VM, VCN, subnet, IGW, route table, security list
```
Also, if you used them:
- **Tailscale** — remove the device at
  [login.tailscale.com/admin/machines](https://login.tailscale.com/admin/machines)
  (destroying the VM doesn't do this for you; the entry just goes offline).
- **Bitwarden** — delete the Secrets Manager project and/or revoke the
  machine account's access token, in the org's Secrets Manager settings.
- Locally: delete `terraform.tfvars`, the generated SSH key pair, and the
  `terraform.tfstate*` files if you're done for good.

Nothing else is left running or billed on the Oracle side once `terraform
destroy` finishes cleanly.

## Layout

- `terraform/` — infrastructure as code for the VM + networking. `terraform
  plan` should always show **no changes** when nothing has drifted.
- `scripts/bootstrap.sh` — idempotent host setup: Docker, Tailscale, UFW,
  `bws` CLI, Claude Code, `gh`, Herdr.
- `scripts/secrets-setup.sh` — interactive, one-time: captures the Bitwarden
  Secrets Manager access token directly on the VM (never passes through
  chat/Claude).
- `scripts/agent-apikey-setup.sh` — lighter alternative: just a flat
  Anthropic API key, no Bitwarden.
- `scripts/compose-up.sh` — pulls secrets from Bitwarden at process start and
  launches the optional n8n/LangGraph stack; this is what the systemd unit
  runs.
- `scripts/lockdown-ssh.sh` — tightens the host firewall to tailnet-only once
  Tailscale is verified running (pair with the matching `network.tf` edit —
  see the walkthrough above).
- `compose/docker-compose.yml` — n8n + LangGraph Platform (Postgres + Redis +
  API). Optional; disabled by default.
- `langgraph/` — placeholder LangGraph graph + Dockerfile; swap `graph.py`
  for your real agent(s).
- `systemd/agent-host.service` — starts the optional compose stack at boot.
  Disabled by default.
- `scripts/provision-agent-user.sh` / `agent-secrets-setup.sh` /
  `setup-agent-egress.sh` / `agent-egress-allowlist.txt` — see "Autonomous
  agents" below.
- `docs/setup-guide.html` — the interactive version of this whole README.

## Autonomous agents (continuous, left running in a Herdr pane)

Each autonomous agent gets its own isolated, resource-capped,
network-restricted Linux user — so a runaway or prompt-injected agent can't
read another project's secrets, your SSH keys, or phone data out anywhere
but an explicit allowlist.

One-time per project:
1. `sudo bash scripts/provision-agent-user.sh <project>` — creates
   `agent-<project>`, a systemd slice CPU/RAM cap,
   `~/projects/<project>/.claude/settings.json` (deny list: secrets/.ssh
   paths, curl/wget/WebFetch, force-push, `rm -rf`), and a `~/bin/start.sh`
   wrapper.
2. Clone the project's own repo as that user, create a Bitwarden Secrets
   Manager project scoped to *only* this agent's secrets (not your master
   token), then `sudo -u agent-<project> -i bash scripts/agent-secrets-setup.sh`
   to capture its token — typed directly into your terminal, never through
   Claude.
3. Extend that project's `.claude/settings.json` allow-list with whatever
   build/test commands it actually needs (it starts deliberately narrow).
4. `sudo bash scripts/setup-agent-egress.sh` — once, covers every current and
   future `agent-*` user: firewalls their outbound traffic to DNS + the hosts
   in `scripts/agent-egress-allowlist.txt` (self-healing every 5 min,
   survives reboot).

Day to day: in a Herdr pane, `sudo -u agent-<project> -i ~/bin/start.sh`,
give it its standing instruction, detach. Reattach from any device over
Tailscale/Remote Control to check in — nothing about the isolation depends
on the pane staying open.

If you want a hard dollar spend cap (not just the plan's usage limits), give
this agent its own Anthropic Console API key — separate from your
interactive login — and set a monthly spend limit + alert on it in the
Console.

## Steady-state

`sudo systemctl enable --now agent-host` starts the optional n8n + LangGraph
stack at boot, secrets injected fresh from Bitwarden every time via
`bws run`. `tailscale serve` publishes it over HTTPS on the tailnet only —
nothing is exposed to the public internet.
