#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$ROOT_DIR/lib/common.sh"
need_root

# Every remote command below uses SSH/2026 from inventory.
for node in ISP HQ-RTR BR-RTR HQ-SRV BR-SRV; do
  remote_run "$node" 'true' >/dev/null
  printf '%s: SSH/2026 OK\n' "$node"
done

remote_run ISP 'systemctl is-active --quiet chronyd && systemctl is-active --quiet nginx && systemctl is-active --quiet nftables && systemctl is-active --quiet sshd'
remote_run HQ-RTR 'sudo -n systemctl is-active --quiet frr && sudo -n systemctl is-active --quiet dhcpd && sudo -n systemctl is-active --quiet nftables && sudo -n systemctl is-active --quiet sshd'
remote_run HQ-RTR 'sudo -n grep -Fq "option domain-name-servers 192.168.4.2;" /etc/dhcp/dhcpd.conf'
remote_run ISP 'grep -Fxq "pool pool.ntp.org iburst prefer minstratum 4" /etc/chrony.conf && grep -Fxq "local stratum 5" /etc/chrony.conf'
remote_run HQ-RTR 'sudo -n grep -Fxq "server 172.16.1.1 iburst" /etc/chrony.conf && sudo -n chronyc tracking | grep -Eq "Leap status[[:space:]]*:[[:space:]]*Normal" && sudo -n chronyc sources -n | grep -Fq "^*"'
remote_run HQ-SRV 'sudo -n grep -Fxq "server 172.16.1.1 iburst" /etc/chrony.conf && sudo -n chronyc sources -n | grep -Fq "^*" && sudo -n mdadm --detail /dev/md0 | grep -q "Raid Level : raid0" && sudo -n test -s /etc/mdadm.conf && sudo -n blkid -s TYPE -o value /dev/md0 | grep -qx ext4'
remote_run BR-RTR 'sudo -n grep -Fxq "server 172.16.2.1 iburst" /etc/chrony.conf && sudo -n chronyc sources -n | grep -Fq "^*"'
remote_run BR-SRV 'sudo -n grep -Fxq "server 172.16.2.1 iburst" /etc/chrony.conf && sudo -n chronyc sources -n | grep -Fq "^*"'
remote_run BR-RTR 'sudo -n systemctl is-active --quiet frr && sudo -n systemctl is-active --quiet chronyd && sudo -n systemctl is-active --quiet nftables && sudo -n systemctl is-active --quiet sshd'
remote_run HQ-SRV 'sudo -n systemctl is-active --quiet named && sudo -n systemctl is-active --quiet rpcbind && sudo -n systemctl is-active --quiet nfs-server && sudo -n systemctl is-active --quiet chronyd && sudo -n systemctl is-active --quiet mariadb && sudo -n systemctl is-active --quiet httpd && sudo -n systemctl is-active --quiet sshd && sudo -n mountpoint -q /raid && sudo -n exportfs -s | grep -Fq "192.168.2.0/28" && sudo -n php -l /var/www/html/index.php'
remote_run BR-SRV 'sudo -n grep -Fxq "nameserver 192.168.1.2" /etc/resolv.conf && sudo -n grep -Fxq "nameserver 192.168.4.2" /etc/resolv.conf'
remote_run HQ-SRV 'sudo -n grep -Fq "allow-transfer { 192.168.4.2; };" /etc/named.conf'
remote_run BR-SRV 'sudo -n systemctl is-active --quiet samba && sudo -n systemctl is-active --quiet chronyd && sudo -n systemctl is-active --quiet docker && sudo -n systemctl is-active --quiet sshd && sudo -n test -s /root/compose.yaml && sudo -n bash -c "cd /root && test \$(docker compose ps --status running -q | wc -l) -ge 2"'

[[ -s /etc/sssd/sssd.conf ]] && grep -qi 'au-team.irpo' /etc/sssd/sssd.conf
for s in sssd chronyd sshd; do systemctl is-active --quiet "$s"; done
getent passwd hquser1 >/dev/null
getent group hq >/dev/null
sudo_rules="$(sudo -l -U hquser1 2>/dev/null)" || die "Samba AD: hquser1 не получает sudo-права группы hq."
for allowed in /bin/cat /usr/bin/cat /bin/grep /usr/bin/grep /bin/id /usr/bin/id; do
  grep -Fq "$allowed" <<<"$sudo_rules" || die "Samba AD: в sudoers отсутствует разрешённая команда $allowed."
done
! grep -Eq 'NOPASSWD:[[:space:]]+ALL([,[:space:]]|$)' <<<"$sudo_rules" || die "Samba AD: обнаружено неограниченное sudo для hquser1."
mountpoint -q /mnt/nfs
grep -Fq 'nfs auto 0 0' /etc/fstab
touch /mnt/nfs/.module2-nfs-verify
rm -f /mnt/nfs/.module2-nfs-verify
grep -Fxq 'server 172.16.1.1 iburst' /etc/chrony.conf
chronyc sources -n | grep -Fq "^*"
rpm -q yandex-browser-stable >/dev/null

# The ready exam report and its DOCX editor are installed locally on HQ-CLI.
DESKTOP_USER="user"
USER_HOME="$(getent passwd "$DESKTOP_USER" | cut -d: -f6)"
DESKTOP_DIR="$(su - "$DESKTOP_USER" -s /bin/bash -c 'xdg-user-dir DESKTOP' 2>/dev/null || true)"
case "$DESKTOP_DIR" in /*) ;; *) DESKTOP_DIR="";; esac
if [[ -z "$DESKTOP_DIR" ]]; then
  if [[ -d "$USER_HOME/Рабочий стол" ]]; then
    DESKTOP_DIR="$USER_HOME/Рабочий стол"
  elif [[ -d "$USER_HOME/Desktop" ]]; then
    DESKTOP_DIR="$USER_HOME/Desktop"
  else
    DESKTOP_DIR="$USER_HOME/Рабочий стол"
  fi
fi
REPORT_PATH="$DESKTOP_DIR/Отчет_DEMO-2026_для_комиссии.docx"
[[ -s "$REPORT_PATH" ]] || die "Отчёт DEMO-2026 не найден на рабочем столе пользователя $DESKTOP_USER."
command -v libreoffice >/dev/null 2>&1 || die "LibreOffice не установлен на HQ-CLI."
find /usr/share/applications -maxdepth 1 -type f -iname '*writer*.desktop' -print -quit | grep -q . || die "Ярлык LibreOffice Writer не найден на HQ-CLI."

# Domain users/group and Ansible reachability.
members="$(remote_run BR-SRV 'sudo -n samba-tool group listmembers hq')"
member_count="$(grep -Ec '^hquser[1-5]$' <<<"$members" || true)"
[[ "$member_count" -eq 5 ]] || die "Samba AD: ожидалось 5 членов группы hq, найдено $member_count."
ansible_out="$(remote_run BR-SRV 'sudo -n ansible all -m ping -o')"
ansible_count="$(grep -c 'SUCCESS =>' <<<"$ansible_out" || true)"
[[ "$ansible_count" -eq 4 ]] || { printf '%s\n' "$ansible_out" >&2; die "Ansible: ожидалось 4 успешных ответа, получено $ansible_count."; }

# Reverse proxy and the two public-facing application paths.
unauth_code="$(curl -sS -o /dev/null -w '%{http_code}' --max-time 15 http://web.au-team.irpo/ || true)"
[[ "$unauth_code" == 401 ]] || die "web.au-team.irpo без пароля должен вернуть HTTP 401, получено $unauth_code."
curl -fsS --max-time 20 -u "WEB:$WEB_PASSWORD" http://web.au-team.irpo/ -o /dev/null
curl -fsS --max-time 20 http://docker.au-team.irpo/ -o /dev/null

# Static SSH forwarding on both routers.
ssh -i "$SSH_KEY_FILE" -p 2026 -o IdentitiesOnly=yes -o BatchMode=yes \
  -o ConnectTimeout=8 -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$SSH_KNOWN_HOSTS" \
  -o GlobalKnownHostsFile=/dev/null sshuser@172.16.1.2 'hostname -f' | grep -qi '^hq-srv\.au-team\.irpo$'
ssh -i "$SSH_KEY_FILE" -p 2026 -o IdentitiesOnly=yes -o BatchMode=yes \
  -o ConnectTimeout=8 -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$SSH_KNOWN_HOSTS" \
  -o GlobalKnownHostsFile=/dev/null sshuser@172.16.2.2 'hostname -f' | grep -qi '^br-srv\.au-team\.irpo$'

printf 'Проверка завершена: основные сервисы, RAID0, NFS, Chrony, четыре узла Ansible, HTTP/Basic Auth и SSH-пробросы отвечают.\n'
