#!/usr/bin/env bash
set -Eeuo pipefail
if ! command -v chronyd >/dev/null 2>&1; then
  if command -v dnf >/dev/null 2>&1; then dnf -y install chrony; else apt-get update -qq && apt-get install -y chrony; fi
fi
conf=/etc/chrony.conf
[[ -f "$conf" ]] || touch "$conf"
sed -ri '/^[[:space:]]*(pool|server)[[:space:]]/s/^/# disabled by module2 NTP: /' "$conf"
printf '\nserver 172.16.2.1 iburst\n' >> "$conf"
systemctl enable --now chronyd >/dev/null
systemctl restart chronyd
timedatectl set-timezone Europe/Samara
