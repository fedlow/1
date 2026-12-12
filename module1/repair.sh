#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname "$0")/../lib/common.sh"
need_root

say "Безопасное исправление базовых параметров модуля 1"
say "Изменяются только IPv4 forwarding и часовой пояс; сетевые адреса/маршруты не перезаписываются."

for item in \
  "ISP|$ISP_HOST|22|root" \
  "HQ-RTR|$HQ_RTR_HOST|22|$SSH_USER_ROUTER" \
  "BR-RTR|$BR_RTR_HOST|22|$SSH_USER_ROUTER"; do
  IFS='|' read -r name host port user <<<"$item"
  if [[ "$user" == root ]]; then
    ssh_script "$host" "$port" "$user" "set -e
      install -d /etc/sysctl.d
      printf 'net.ipv4.ip_forward = 1\n' > /etc/sysctl.d/90-lab-forwarding.conf
      sysctl --system >/dev/null
    " && ok "$name forwarding" || warn "$name forwarding"
  else
    ssh_script "$host" "$port" "$user" "set -e
      install -d /etc/sysctl.d
      printf 'net.ipv4.ip_forward = 1\n' > /etc/sysctl.d/90-lab-forwarding.conf
      sysctl --system >/dev/null
    " && ok "$name forwarding" || warn "$name forwarding"
  fi
done

say "Часовой пояс не менялся автоматически: сверить требование экзамена и config/inventory.env."
