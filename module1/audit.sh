#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname "$0")/../lib/common.sh"
need_root

printf 'Проверка модуля 1\n'
check_ssh ISP "$ISP_HOST" 22 "$SSH_USER_ROOT" || true
check_ssh HQ-RTR "$HQ_RTR_HOST" 22 "$SSH_USER_ROUTER" || true
check_ssh BR-RTR "$BR_RTR_HOST" 22 "$SSH_USER_ROUTER" || true
check_ssh HQ-SRV "$HQ_SRV_HOST" "$SSH_PORT_SERVER" "$SSH_USER_SERVER" || true
check_ssh BR-SRV "$BR_SRV_HOST" "$SSH_PORT_SERVER" "$SSH_USER_SERVER" || true
check_ssh HQ-CLI "$HQ_CLI_HOST" 22 root || true

remote_check() {
  local name="$1" host="$2" port="$3" user="$4" cmd="$5"
  if ssh_run "$host" "$port" "$user" "$cmd" >/dev/null 2>&1; then
    ok "$name"
  else
    warn "$name"
  fi
}

remote_check "ISP forwarding" "$ISP_HOST" 22 root "sysctl -n net.ipv4.ip_forward | grep -qx 1"
remote_check "HQ-RTR forwarding" "$HQ_RTR_HOST" 22 "$SSH_USER_ROUTER" "sudo -n sysctl -n net.ipv4.ip_forward | grep -qx 1"
remote_check "BR-RTR forwarding" "$BR_RTR_HOST" 22 "$SSH_USER_ROUTER" "sudo -n sysctl -n net.ipv4.ip_forward | grep -qx 1"
remote_check "HQ-SRV SSH/2026" "$HQ_SRV_HOST" 2026 "$SSH_USER_SERVER" "id"
remote_check "BR-SRV SSH/2026" "$BR_SRV_HOST" 2026 "$SSH_USER_SERVER" "id"

remote_check "HQ-SRV DNS service" "$HQ_SRV_HOST" 2026 "$SSH_USER_SERVER" "sudo -n systemctl is-active named"
remote_check "HQ-SRV web service" "$HQ_SRV_HOST" 2026 "$SSH_USER_SERVER" "sudo -n systemctl is-active httpd"
remote_check "BR-SRV Docker service" "$BR_SRV_HOST" 2026 "$SSH_USER_SERVER" "sudo -n systemctl is-active docker"

remote_check "HQ-RTR DHCP service/config" "$HQ_RTR_HOST" 22 "$SSH_USER_ROUTER" "sudo -n grep -Rqi dhcp /etc 2>/dev/null"
remote_check "HQ-RTR tunnel interface" "$HQ_RTR_HOST" 22 "$SSH_USER_ROUTER" "sudo -n ip -d link show tun1"
remote_check "BR-RTR tunnel interface" "$BR_RTR_HOST" 22 "$SSH_USER_ROUTER" "sudo -n ip -d link show tun1"
remote_check "HQ-RTR NAT rules" "$HQ_RTR_HOST" 22 "$SSH_USER_ROUTER" "sudo -n nft list ruleset | grep -qi masquerade"
remote_check "BR-RTR NAT rules" "$BR_RTR_HOST" 22 "$SSH_USER_ROUTER" "sudo -n nft list ruleset | grep -qi masquerade"

say "Проверка завершена. Строки [ !! ] требуют ручной проверки; это не автоматическое заключение о провале задания."
