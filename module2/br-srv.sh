#!/usr/bin/env bash
set -Eeuo pipefail
LAB_PASSWORD='P@ssw0rd'
REALM='AU-TEAM.IRPO'
WORKGROUP='AU-TEAM'
install_pkg() { if command -v dnf >/dev/null 2>&1; then dnf -y install "$@"; else apt-get update -qq && apt-get install -y "$@"; fi; }

# Samba AD DC. Do not reprovision an already working domain.
if ! command -v samba-tool >/dev/null 2>&1; then
  # RED OS 8 documents the Samba DC package family as samba* and krb5*.
  install_pkg 'samba*' 'krb5*'
fi
command -v samba-tool >/dev/null 2>&1 || { echo 'samba-tool не установлен: проверь доступность пакета Samba AD DC в репозитории RED OS.' >&2; exit 41; }
if [[ ! -s /var/lib/samba/private/sam.ldb ]]; then
  if [[ -f /etc/samba/smb.conf ]]; then
    mv /etc/samba/smb.conf "/etc/samba/smb.conf.pre-ad.$(date +%Y%m%d%H%M%S)"
  fi
  systemctl disable --now smb nmb winbind named 2>/dev/null || true
  if [[ -f /etc/systemd/resolved.conf ]]; then
    if grep -q '^#*DNSStubListener=' /etc/systemd/resolved.conf; then
      sed -ri 's/^#*DNSStubListener=.*/DNSStubListener=no/' /etc/systemd/resolved.conf
    else
      printf '\nDNSStubListener=no\n' >> /etc/systemd/resolved.conf
    fi
  fi
  systemctl disable --now systemd-resolved 2>/dev/null || true
  samba-tool domain provision --use-rfc2307 --realm="$REALM" --domain="$WORKGROUP" \
    --server-role=dc --dns-backend=SAMBA_INTERNAL --adminpass="$LAB_PASSWORD"
fi

if [[ -f /var/lib/samba/private/krb5.conf ]]; then cp -f /var/lib/samba/private/krb5.conf /etc/krb5.conf; fi
# The DC must resolve its own AD records; Samba DNS forwards external queries to ISP.
if grep -q '^\[global\]' /etc/samba/smb.conf && ! grep -q '^\s*dns forwarder' /etc/samba/smb.conf; then
  sed -i '/^\[global\]/a\\tdns forwarder = 77.88.8.8' /etc/samba/smb.conf
fi
# Replace stale systemd-resolved stub forwarder from the initial Samba configuration.
if grep -qE '^[[:space:]]*dns forwarder[[:space:]]*=' /etc/samba/smb.conf; then
  sed -ri 's|^[[:space:]]*dns forwarder[[:space:]]*=.*|\tdns forwarder = 77.88.8.8|' /etc/samba/smb.conf
else
  sed -i '/^\[global\]/a\	dns forwarder = 77.88.8.8' /etc/samba/smb.conf
fi
# RED OS 8 service unit is samba.service for the AD DC.
systemctl enable --now samba
testparm -s >/dev/null
systemctl restart samba
samba-tool domain info 127.0.0.1 >/dev/null

# Point NetworkManager and the resolver at the Samba DNS service on BR-SRV.
profile=""
while IFS= read -r name; do
  dev="$(nmcli -g connection.interface-name connection show "$name" 2>/dev/null || true)"
  if [[ "$dev" == "enp0s3" ]]; then profile="$name"; break; fi
done < <(nmcli -g NAME connection show)
if [[ -n "$profile" ]]; then
  nmcli connection modify "$profile" ipv4.ignore-auto-dns yes ipv4.dns "192.168.1.2 192.168.4.2" ipv4.dns-search au-team.irpo
fi
cp -a /etc/resolv.conf "/etc/resolv.conf.pre-ad.$(date +%Y%m%d%H%M%S)" 2>/dev/null || true
rm -f /etc/resolv.conf
printf 'search au-team.irpo\nnameserver 192.168.1.2\nnameserver 192.168.4.2\n' > /etc/resolv.conf
chmod 0644 /etc/resolv.conf
if [[ -n "$profile" ]]; then nmcli connection up "$profile" >/dev/null || true; fi

samba-tool domain passwordsettings set --min-pwd-length=8 --account-lockout-threshold=5
samba-tool group add hq >/dev/null 2>&1 || true
for i in 1 2 3 4 5; do
  samba-tool user add "hquser$i" "$LAB_PASSWORD" >/dev/null 2>&1 || samba-tool user setpassword "hquser$i" --newpassword="$LAB_PASSWORD" >/dev/null
  samba-tool group addmembers hq "hquser$i" >/dev/null 2>&1 || true
done
for rec in 'web 172.16.1.1' 'docker 172.16.2.1' 'hq-rtr 192.168.1.1' 'br-rtr 192.168.4.1' 'hq-srv 192.168.1.2' 'hq-cli 192.168.2.2' 'br-srv 192.168.4.2'; do
  set -- $rec
  samba-tool dns add 127.0.0.1 au-team.irpo "$1" A "$2" -U "Administrator%$LAB_PASSWORD" >/dev/null 2>&1 || true
done

# Chrony client from the BR-facing ISP interface.
if ! command -v chronyd >/dev/null 2>&1; then install_pkg chrony; fi
conf=/etc/chrony.conf
[[ -f "$conf" ]] || touch "$conf"
sed -ri '/^[[:space:]]*(pool|server)[[:space:]]/s/^/#/' "$conf"
printf '\nserver 172.16.2.1 iburst\n' >> "$conf"
systemctl enable --now chronyd >/dev/null
systemctl restart chronyd

# Docker stack from Additional.iso; detect the data CD by size, not by assuming sr0/sr1.
if ! command -v docker >/dev/null 2>&1; then
  install_pkg docker-ce docker-ce-cli && install_pkg docker-compose
fi
systemctl enable --now docker >/dev/null
ISO_MNT=/mnt/additional-iso
mkdir -p "$ISO_MNT"
if ! mountpoint -q "$ISO_MNT"; then
  iso_dev="$(lsblk -brpno NAME,TYPE,FSTYPE | awk '$2=="rom" && $3=="iso9660" {print $1; exit}')"
  if [[ -n "$iso_dev" ]]; then mount -o ro "$iso_dev" "$ISO_MNT" 2>/dev/null || true; fi
fi
[[ -f "$ISO_MNT/compose.yaml" ]] || { echo 'Не найден compose.yaml в Additional.iso.' >&2; exit 42; }
[[ -d "$ISO_MNT/docker" ]] || { echo 'Не найдена папка /docker в Additional.iso.' >&2; exit 43; }
if ! docker compose version >/dev/null 2>&1; then
  if command -v dnf >/dev/null 2>&1; then install_pkg docker-compose || install_pkg docker-compose; fi
fi
docker compose version >/dev/null
shopt -s nullglob
archives=("$ISO_MNT"/docker/*.tar "$ISO_MNT"/docker/*.tar.gz "$ISO_MNT"/docker/*.tgz)
[[ ${#archives[@]} -gt 0 ]] || { echo 'Не найдены архивы Docker-образов в Additional.iso/docker.' >&2; exit 44; }
for archive in "${archives[@]}"; do docker load -i "$archive" >/dev/null; done
cp -f "$ISO_MNT/compose.yaml" /root/compose.yaml
cd /root
docker compose up -d

if systemctl is-active --quiet firewalld 2>/dev/null; then
  for port in 53/tcp 53/udp 88/tcp 88/udp 135/tcp 137/udp 138/udp 139/tcp 389/tcp 389/udp 445/tcp 464/tcp 464/udp 636/tcp 3268/tcp 3269/tcp 49152-65535/tcp 8080/tcp; do
    firewall-cmd --permanent --add-port="$port" >/dev/null
  done
  firewall-cmd --reload >/dev/null
fi
