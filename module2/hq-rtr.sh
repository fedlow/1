#!/usr/bin/env bash
set -Eeuo pipefail
if ! command -v chronyd >/dev/null 2>&1; then
  if command -v dnf >/dev/null 2>&1; then dnf -y install chrony; else apt-get update -qq && apt-get install -y chrony; fi
fi
conf=/etc/chrony.conf
[[ -f "$conf" ]] || touch "$conf"
tmp="${conf}.exam.tmp"
awk '
  $1 == "pool" || $1 == "server" {
    if ($1 == "server" && $2 == "172.16.1.1" && !source_found) {
      print "server 172.16.1.1 iburst"
      source_found=1
    } else if ($1 == "server" && $2 == "172.16.1.1") {
      next
    } else {
      print "# disabled default NTP source: " $0
    }
    next
  }
  { print }
  END { if (!source_found) print "server 172.16.1.1 iburst" }
' "$conf" > "$tmp"
cat "$tmp" > "$conf"
rm -f "$tmp"
systemctl enable --now chronyd >/dev/null
systemctl restart chronyd
