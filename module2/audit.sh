#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname "$0")/../lib/common.sh"
need_root

say "Проверка модуля 2"
check_ssh HQ-SRV "$HQ_SRV_HOST" 2026 "$SSH_USER_SERVER" || true
check_ssh BR-SRV "$BR_SRV_HOST" 2026 "$SSH_USER_SERVER" || true
check_ssh HQ-CLI "$HQ_CLI_HOST" 22 root || true
check_ssh HQ-RTR "$HQ_RTR_HOST" 22 "$SSH_USER_ROUTER" || true
check_ssh BR-RTR "$BR_RTR_HOST" 22 "$SSH_USER_ROUTER" || true
check_ssh ISP "$ISP_HQ_IP" 22 root || true

check_remote() {
  local label="$1" host="$2" port="$3" user="$4" cmd="$5"
  if ssh_run "$host" "$port" "$user" "$cmd" >/dev/null 2>&1; then ok "$label"; else warn "$label"; fi
}

check_remote "Task 1 Samba AD" "$BR_SRV_HOST" 2026 "$SSH_USER_SERVER" "sudo -n samba-tool domain info 127.0.0.1"
check_remote "Task 2 RAID md0" "$HQ_SRV_HOST" 2026 "$SSH_USER_SERVER" "test -b /dev/md0"
check_remote "Task 3 NFS export" "$HQ_SRV_HOST" 2026 "$SSH_USER_SERVER" "sudo -n exportfs -v | grep -q /raid/nfs"
check_remote "Task 3 HQ-CLI mount" "$HQ_CLI_HOST" 22 root "mountpoint -q /mnt/nfs"
check_remote "Task 4 Chrony ISP" "$ISP_HQ_IP" 22 root "systemctl is-active chronyd"
check_remote "Task 5 Ansible" "$BR_SRV_HOST" 2026 "$SSH_USER_SERVER" "ansible --version"
check_remote "Task 6 Docker" "$BR_SRV_HOST" 2026 "$SSH_USER_SERVER" "docker ps --format '{{.Names}}' | grep -qE '^(db|testapp|tespapp)$'"
check_remote "Task 7 Apache" "$HQ_SRV_HOST" 2026 "$SSH_USER_SERVER" "systemctl is-active httpd"
check_remote "Task 8 HQ DNAT" "$HQ_RTR_HOST" 22 "$SSH_USER_ROUTER" "sudo -n nft list ruleset | grep -q '8080'"
check_remote "Task 8 BR DNAT" "$BR_RTR_HOST" 22 "$SSH_USER_ROUTER" "sudo -n nft list ruleset | grep -q '8080'"
check_remote "Task 9 Nginx ISP" "$ISP_HQ_IP" 22 root "systemctl is-active nginx"
check_remote "Task 10 htpasswd" "$ISP_HQ_IP" 22 root "test -s /etc/nginx/.htpasswd"
check_remote "Task 11 Yandex Browser" "$HQ_CLI_HOST" 22 root "rpm -q yandex-browser-stable"
say "Проверка завершена."
