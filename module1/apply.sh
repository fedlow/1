#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT_DIR/lib/common.sh"
need_root

for node in ISP HQ-RTR BR-RTR HQ-SRV BR-SRV; do
  remote_root_script "$node" "$ROOT_DIR/module1/apply-remote.sh"
done

hostnamectl set-hostname hq-cli.au-team.irpo
timedatectl set-timezone "$TIMEZONE"
# Keep the physical parent unnumbered; HQ-CLI receives its address on VLAN 200.
parent_profile=""
while IFS= read -r name; do
  dev="$(nmcli -g connection.interface-name connection show "$name" 2>/dev/null || true)"
  if [[ "$dev" == "enp0s3" ]]; then parent_profile="$name"; break; fi
done < <(nmcli -g NAME connection show)
if [[ -n "$parent_profile" ]]; then
  nmcli connection modify "$parent_profile" ipv4.method disabled ipv4.addresses "" ipv4.gateway ""
  nmcli connection up "$parent_profile" >/dev/null || true
fi
# Keep HQ-CLI on DHCP in VLAN 200; create the profile only if it is missing.
found=""
while IFS= read -r name; do
  dev="$(nmcli -g connection.interface-name connection show "$name" 2>/dev/null || true)"
  if [[ "$dev" == "enp0s3.200" ]]; then found="$name"; break; fi
done < <(nmcli -g NAME connection show)
if [[ -z "$found" ]]; then
  nmcli connection add type vlan con-name exam-vlan200 ifname enp0s3.200 dev enp0s3 id 200 ipv4.method auto ipv6.method disabled >/dev/null
  found=exam-vlan200
fi
# Existing profiles may have been temporarily changed to a static address
# during recovery. Force DHCP on every run, not only when creating the profile.
nmcli connection modify "$found" \
  connection.autoconnect yes \
  ipv4.method auto \
  ipv4.addresses "" \
  ipv4.gateway "" \
  ipv4.dns "" \
  ipv4.ignore-auto-dns no \
  ipv4.dns-search "" \
  ipv6.method disabled
# Drop the old lease so HQ-CLI receives the corrected Module 1 DNS option.
nmcli connection down "$found" >/dev/null 2>&1 || true
nmcli --wait 40 connection up "$found" >/dev/null

