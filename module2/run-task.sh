#!/usr/bin/env bash
set -Eeuo pipefail
source "$(dirname "$0")/../lib/common.sh"
need_root

task="${1:-}"
case "$task" in
  1)
    say "Task 1 уже проверяется audit.sh. Домен/пользователи/доверие не перезаписываются без проверки текущего Samba AD."
    ssh_run "$BR_SRV_HOST" 2026 "$SSH_USER_SERVER" 'sudo -n samba-tool domain info 127.0.0.1'
    ;;
  2)
    say "Task 2: RAID0. Автоматическая разметка отключена до подтверждения двух пустых дополнительных дисков по 1 ГБ."
    ssh_run "$HQ_SRV_HOST" 2026 "$SSH_USER_SERVER" 'lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT'
    ;;
  3)
    say "Task 3: NFS. Проверка текущего состояния:"
    ssh_run "$HQ_SRV_HOST" 2026 "$SSH_USER_SERVER" 'sudo -n exportfs -v; ls -ld /raid /raid/nfs 2>/dev/null || true'
    ssh_run "$HQ_CLI_HOST" 22 root 'findmnt /mnt/nfs || true; grep -n nfs /etc/fstab || true'
    ;;
  4)
    say "Task 4: Chrony. Проверка ISP и клиентов:"
    ssh_run "$ISP_HQ_IP" 22 root 'systemctl status chronyd --no-pager; chronyc tracking || true'
    ;;
  5)
    say "Task 5: Ansible. Проверка BR-SRV:"
    ssh_run "$BR_SRV_HOST" 2026 "$SSH_USER_SERVER" 'ansible --version; ansible all -m ping -o'
    ;;
  6)
    say "Task 6: Docker. Проверка BR-SRV:"
    ssh_run "$BR_SRV_HOST" 2026 "$SSH_USER_SERVER" 'docker ps -a; docker compose ls'
    ;;
  7)
    say "Task 7: Web stack. Проверка HQ-SRV:"
    ssh_run "$HQ_SRV_HOST" 2026 "$SSH_USER_SERVER" 'systemctl status httpd mariadb --no-pager; curl -sSI http://127.0.0.1:8080 || true'
    ;;
  8)
    say "Task 8: DNAT. Проверка правил на маршрутизаторах:"
    ssh_run "$HQ_RTR_HOST" 22 "$SSH_USER_ROUTER" 'sudo -n nft list ruleset'
    ssh_run "$BR_RTR_HOST" 22 "$SSH_USER_ROUTER" 'sudo -n nft list ruleset'
    ;;
  9|10)
    say "Task $task: Nginx reverse proxy/auth. Проверка ISP:"
    ssh_run "$ISP_HQ_IP" 22 root 'nginx -t; systemctl status nginx --no-pager; ls -l /etc/nginx/.htpasswd 2>/dev/null || true'
    ;;
  11)
    say "Task 11: Yandex Browser."
    ssh_run "$HQ_CLI_HOST" 22 root 'rpm -q yandex-browser-stable || dnf install -y yandex-browser-stable'
    ;;
  *)
    fail "Использование: $0 1..11"
    exit 2
    ;;
esac
