# Discovered baseline (as of 2026-11-15)

Recorded from the live tenancy via `oci` CLI before import into Terraform state.
This file is the human-readable snapshot; the `.tf` files are the enforced source of truth going forward.

Real OCIDs and IPs are redacted here — they're account-specific identifiers,
not needed to read this file, and this repo may be shared. They're never
read by Terraform itself (only the `.tf` files are); keep your own private
note of the real values if you want them for reference.

- Tenancy OCID: `<redacted>`
- Region: `il-jerusalem-1`
- Availability domain: `RkJG:IL-JERUSALEM-1-AD-1`
- No sub-compartments — everything lives in the root (tenancy) compartment.

## Compute instance "free-vm"
- OCID: `<redacted>`
- Shape: `VM.Standard.A1.Flex` — 4 OCPU / 24 GB RAM (Always Free allotment, fully used)
- Image: Canonical-Ubuntu-24.04-aarch64-2026.11.05-0 (`ocid1.image.oc1.il-jerusalem-1.aaaaaaaap6hkqtjqwwblgh2mxkhn6nfhbzw7d2huv2onmvxggn3od4nj67dq` — Oracle's own published image ID, the same for every customer in this region, not account-specific)
- **Architecture: ARM64/aarch64** (Ampere Altra) — all container images pulled later must have arm64 builds
- Boot volume: 200 GB, 10 VPUs/GB (`<redacted>`)
- Public IP: `<redacted>`
- Private IP: `<redacted>`
- SSH authorized key in instance metadata has been rotated since this snapshot was taken — see git log, not this file, for the current state.

## Networking
- VCN `vcn-20261113-0948` — CIDR `10.0.0.0/16` (`<redacted>`)
- Subnet `subnet-20261113-0948` — CIDR `10.0.0.0/24`, public (prohibit_public_ip_on_vnic = false)
- Internet Gateway `Internet Gateway vcn-20261113-0948` — enabled
- Default route table: `0.0.0.0/0` → Internet Gateway
- Default security list ingress: TCP/22 from `100.64.0.0/10` (Tailscale CGNAT range only); ICMP type 3 code 4 from `0.0.0.0/0`; ICMP type 3 from `10.0.0.0/16`
- Default security list egress: all protocols to `0.0.0.0/0`
- SSH (22) is restricted to the Tailscale CGNAT range at both layers: the OCI security list above, and host-level UFW (`22/tcp on tailscale0` + `22/tcp from 100.64.0.0/10`) via `scripts/lockdown-ssh.sh`. The public IP no longer answers on port 22 — verified 2026-11-16.

## Next steps once this is imported
1. `terraform plan` should show **no changes** (config matches reality exactly).
2. ~~Lock down the security list to Tailscale-only once `tailscale up` is confirmed working over SSH.~~ Done 2026-11-16.
3. Run the bootstrap script (Docker, Tailscale, UFW, Bitwarden Secrets Manager CLI, n8n + LangGraph Platform compose stack).
