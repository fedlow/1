#!/usr/bin/env bash
set -Eeuo pipefail
if ! command -v chronyd >/dev/null 2>&1; then
  if command -v dnf >/dev/null 2>&1; then dnf -y install chrony; else apt-get update -qq && apt-get install -y chrony; fi
fi
conf=/etc/chrony.conf
[[ -f "$conf" ]] || touch "$conf"
grep -qE '^server[[:space:]]+172\.16\.2\.1([[:space:]]|$)' "$conf" || printf '\nserver 172.16.2.1 iburst prefer\n' >> "$conf"
systemctl enable --now chronyd >/dev/null
systemctl restart chronyd
timedatectl set-timezone Europe/Samara
