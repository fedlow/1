#!/usr/bin/env bash
set -Eeuo pipefail
LAB_PASSWORD='P@ssw0rd'
BR_SRV_IP='192.168.4.2'
DOMAIN='au-team.irpo'
install_pkg() { if command -v dnf >/dev/null 2>&1; then dnf -y install "$@"; else apt-get update -qq && apt-get install -y "$@"; fi; }

hostnamectl set-hostname hq-cli.au-team.irpo
timedatectl set-timezone Europe/Samara

# Direct the domain-join DNS queries to the Samba AD DC on BR-SRV.
profile=""
while IFS= read -r name; do
  dev="$(nmcli -g connection.interface-name connection show "$name" 2>/dev/null || true)"
  if [[ "$dev" == "enp0s3.200" ]]; then profile="$name"; break; fi
done < <(nmcli -g NAME connection show)
if [[ -z "$profile" ]]; then
  nmcli connection add type vlan con-name exam-vlan200 ifname enp0s3.200 dev enp0s3 id 200 ipv4.method auto ipv6.method disabled >/dev/null
  profile=exam-vlan200
fi
nmcli connection modify "$profile" ipv4.ignore-auto-dns yes ipv4.dns "$BR_SRV_IP" ipv4.dns-search "$DOMAIN"
nmcli connection up "$profile" >/dev/null || true
grep -vE '(^|[[:space:]])(br-srv\.au-team\.irpo|web\.au-team\.irpo|docker\.au-team\.irpo)([[:space:]]|$)' /etc/hosts > /etc/hosts.exam.tmp || true
printf '192.168.4.2 br-srv.au-team.irpo br-srv\n172.16.1.1 web.au-team.irpo\n172.16.2.1 docker.au-team.irpo\n' >> /etc/hosts.exam.tmp
cat /etc/hosts.exam.tmp > /etc/hosts
rm -f /etc/hosts.exam.tmp

if command -v system-auth >/dev/null 2>&1; then
  if ! realm list 2>/dev/null | grep -qi "$DOMAIN" && ! grep -qi "$DOMAIN" /etc/sssd/sssd.conf 2>/dev/null; then
    system-auth write ad AU-TEAM.IRPO hq-cli AU-TEAM Administrator "$LAB_PASSWORD" || true
    sleep 2
    if ! grep -qi "$DOMAIN" /etc/sssd/sssd.conf 2>/dev/null && ! (command -v realm >/dev/null 2>&1 && realm list 2>/dev/null | grep -qi "$DOMAIN"); then
      echo 'HQ-CLI не вступил в домен Samba AD; SSSD не содержит au-team.irpo.' >&2
      exit 52
    fi
  fi
elif command -v realm >/dev/null 2>&1; then
  if ! realm list 2>/dev/null | grep -qi "$DOMAIN"; then
    install_pkg realmd sssd adcli oddjob oddjob-mkhomedir krb5-workstation samba-common-tools
    printf '%s\n' "$LAB_PASSWORD" | realm join --user=Administrator AU-TEAM.IRPO
  fi
else
  install_pkg task-auth-ad-sssd || install_pkg realmd sssd adcli oddjob oddjob-mkhomedir
  command -v system-auth >/dev/null 2>&1 || { echo 'Не найден system-auth/realmd для присоединения HQ-CLI к домену.' >&2; exit 51; }
  system-auth write ad AU-TEAM.IRPO hq-cli AU-TEAM Administrator "$LAB_PASSWORD"
fi
# The exam uses short AD logins (hquserN) and the short group name (hq).
SSSD_CONF=/etc/sssd/sssd.conf
if [[ -f "$SSSD_CONF" ]]; then
  if grep -qE '^\[domain/au-team\.irpo\]' "$SSSD_CONF"; then
    if grep -qE '^[[:space:]]*use_fully_qualified_names[[:space:]]*=' "$SSSD_CONF"; then
      sed -ri '/^\[domain\/au-team\.irpo\]/,/^\[/{s/^[[:space:]]*use_fully_qualified_names[[:space:]]*=.*/use_fully_qualified_names = False/;}' "$SSSD_CONF"
    else
      sed -i '/^\[domain\/au-team\.irpo\]/a use_fully_qualified_names = False' "$SSSD_CONF"
    fi
    chmod 0600 "$SSSD_CONF"
  fi
fi
command -v sss_cache >/dev/null 2>&1 && sss_cache -E || true
systemctl enable --now sssd >/dev/null
systemctl restart sssd
for attempt in 1 2 3 4 5; do
  getent passwd hquser1 >/dev/null 2>&1 && getent group hq >/dev/null 2>&1 && break
  sleep 2
done
getent passwd hquser1 >/dev/null 2>&1 || { echo 'SSSD не разрешает доменного пользователя hquser1.' >&2; exit 53; }
getent group hq >/dev/null 2>&1 || { echo 'SSSD не разрешает доменную группу hq.' >&2; exit 54; }

# Restricted sudo rights for AD group hq, as required by task 2.1.
install -d -m 0755 /etc/sudoers.d
cat > /etc/sudoers.d/hq <<'SUDO'
%hq ALL=(ALL) NOPASSWD: /bin/cat, /usr/bin/cat, /bin/grep, /usr/bin/grep, /bin/id, /usr/bin/id
SUDO
chmod 0440 /etc/sudoers.d/hq
visudo -c >/dev/null

# NFS automount: HQ-CLI is 192.168.2.2/28, HQ-SRV is 192.168.1.2.
if ! command -v mount.nfs >/dev/null 2>&1; then install_pkg nfs-utils; fi
mkdir -p /mnt/nfs
chmod -R 0777 /mnt/nfs
if [[ -f /etc/fstab ]]; then grep -vE '[[:space:]]/mnt/nfs[[:space:]]' /etc/fstab > /etc/fstab.exam.tmp || true; else : > /etc/fstab.exam.tmp; fi
printf '192.168.1.2:/raid/nfs /mnt/nfs nfs auto 0 0\n' >> /etc/fstab.exam.tmp
cat /etc/fstab.exam.tmp > /etc/fstab
rm -f /etc/fstab.exam.tmp
systemctl daemon-reload
mountpoint -q /mnt/nfs || mount /mnt/nfs

# Chrony client uses the ISP HQ-facing address.
if ! command -v chronyd >/dev/null 2>&1; then install_pkg chrony; fi
conf=/etc/chrony.conf
[[ -f "$conf" ]] || touch "$conf"
sed -ri '/^[[:space:]]*(pool|server)[[:space:]]/s/^/#/' "$conf"
printf '\nserver 172.16.1.1 iburst\n' >> "$conf"
systemctl enable --now chronyd >/dev/null
systemctl restart chronyd

if ! rpm -q yandex-browser-stable >/dev/null 2>&1; then
  if command -v dnf >/dev/null 2>&1; then
    dnf -y install yandex-browser-stable || { dnf -y install yandex-browser-release && dnf -y install yandex-browser-stable; }
  else
    apt-get update -qq && apt-get install -y yandex-browser-stable
  fi
fi

# Permit the Ansible controller on BR-SRV to reach HQ-CLI's local sshuser account.
if command -v semanage >/dev/null 2>&1; then
  semanage port -a -t ssh_port_t -p tcp 2026 2>/dev/null || semanage port -m -t ssh_port_t -p tcp 2026 2>/dev/null || true
fi
if systemctl is-active --quiet firewalld 2>/dev/null; then
  firewall-cmd --permanent --add-port=2026/tcp >/dev/null
  firewall-cmd --reload >/dev/null
fi
sshd -t
systemctl enable --now sshd >/dev/null
systemctl restart sshd

# Install the document viewer and place the ready exam report on the logged-in user's desktop.
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
bash "$ROOT_DIR/module2/hq-cli-desktop.sh"
