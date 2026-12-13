#!/usr/bin/env bash
set -Eeuo pipefail
LAB_PASSWORD='P@ssw0rd'
NFS_NET='192.168.2.0/28'
install_pkg() { if command -v dnf >/dev/null 2>&1; then dnf -y install "$@"; else apt-get update -qq && apt-get install -y "$@"; fi; }

if ! command -v mdadm >/dev/null 2>&1; then install_pkg mdadm; fi
mdadm --assemble --scan >/dev/null 2>&1 || true
udevadm settle 2>/dev/null || true
if [[ ! -e /dev/md0 ]]; then
  if ! command -v parted >/dev/null 2>&1; then install_pkg parted; fi
  mapfile -t disks < <(lsblk -dnbo NAME,SIZE,TYPE | awk '$3=="disk" && $2>=800000000 && $2<=1300000000 {print "/dev/"$1}')
  clean=()
  for d in "${disks[@]}"; do
    [[ -b "$d" ]] || continue
    [[ "$(lsblk -nr "$d" | wc -l)" -eq 1 ]] || continue
    [[ -z "$(lsblk -nrpo MOUNTPOINT "$d" | tr -d '[:space:]')" ]] || continue
    if wipefs -n "$d" 2>/dev/null | grep -q .; then continue; fi
    clean+=("$d")
  done
  [[ ${#clean[@]} -ge 2 ]] || { echo 'Не найдены два пустых дополнительных диска 1 ГБ; существующие диски не тронуты.' >&2; exit 31; }

  parts=()
  for d in "${clean[@]:0:2}"; do
    parted -s "$d" mklabel msdos
    parted -s "$d" mkpart primary 1MiB 100%
    parted -s "$d" set 1 raid on
    partprobe "$d" 2>/dev/null || true
  done
  udevadm settle
  for d in "${clean[@]:0:2}"; do
    p="$(lsblk -lnpo NAME,TYPE "$d" | awk '$2=="part" {print $1; exit}')"
    [[ -b "$p" ]] || { echo "Не создан RAID-раздел на $d." >&2; exit 33; }
    parts+=("$p")
  done
  mdadm --create /dev/md0 --level=0 --raid-devices=2 "${parts[0]}" "${parts[1]}" --run
  udevadm settle
fi

mkdir -p /raid
if [[ "$(blkid -s TYPE -o value /dev/md0 2>/dev/null || true)" != "ext4" ]]; then
  if blkid /dev/md0 >/dev/null 2>&1; then echo 'На /dev/md0 уже есть файловая система отличная от ext4; форматирование отменено.' >&2; exit 32; fi
  mkfs.ext4 -F /dev/md0
fi
mdadm --detail --scan > /etc/mdadm.conf
if [[ -f /etc/fstab ]]; then
  awk '$2 != "/raid" {print}' /etc/fstab > /etc/fstab.exam.tmp
else
  : > /etc/fstab.exam.tmp
fi
printf '/dev/md0 /raid ext4 defaults 0 0\n' >> /etc/fstab.exam.tmp
cat /etc/fstab.exam.tmp > /etc/fstab
rm -f /etc/fstab.exam.tmp
systemctl daemon-reload
mountpoint -q /raid || mount -av

if ! command -v exportfs >/dev/null 2>&1; then install_pkg nfs-utils; fi
mkdir -p /raid/nfs
chmod 0777 /raid/nfs
if [[ -f /etc/exports ]]; then grep -vE '^/raid/nfs[[:space:]]' /etc/exports > /etc/exports.exam.tmp || true; else : > /etc/exports.exam.tmp; fi
printf '/raid/nfs %s(rw,no_root_squash,sync,no_subtree_check)\n' "$NFS_NET" >> /etc/exports.exam.tmp
cat /etc/exports.exam.tmp > /etc/exports
rm -f /etc/exports.exam.tmp
exportfs -arv
systemctl enable --now rpcbind nfs-server >/dev/null

# Chrony client of ISP, HQ-facing interface.
if ! command -v chronyd >/dev/null 2>&1; then install_pkg chrony; fi
conf=/etc/chrony.conf
[[ -f "$conf" ]] || touch "$conf"
upstream='172.16.1.1'
tmp="${conf}.exam.tmp"
awk -v upstream="$upstream" '
  $1 == "pool" || $1 == "server" {
    if ($1 == "server" && $2 == upstream && !source_found) {
      print "server " upstream " iburst"
      source_found=1
    } else if ($1 == "server" && $2 == upstream) {
      next
    } else {
      print "# disabled default NTP source: " $0
    }
    next
  }
  { print }
  END {
    if (!source_found) print "server " upstream " iburst"
  }
' "$conf" > "$tmp"
cat "$tmp" > "$conf"
rm -f "$tmp"
systemctl enable --now chronyd >/dev/null
systemctl restart chronyd

# Apache/PHP/MariaDB application and supplied data from Additional.iso.
if ! command -v httpd >/dev/null 2>&1; then install_pkg httpd; fi
if ! command -v mariadb >/dev/null 2>&1 && ! command -v mysql >/dev/null 2>&1; then install_pkg mariadb-server; fi
install_pkg php php-mysqlnd >/dev/null 2>&1 || install_pkg php php-mysql
systemctl enable --now mariadb httpd >/dev/null

ISO_MNT=/mnt/additional-iso
mkdir -p "$ISO_MNT"
if ! mountpoint -q "$ISO_MNT"; then
  iso_dev="$(lsblk -brpno NAME,TYPE,FSTYPE | awk '$2=="rom" && $3=="iso9660" {print $1; exit}')"
  if [[ -n "$iso_dev" ]]; then mount -o ro "$iso_dev" "$ISO_MNT" 2>/dev/null || true; fi
fi
[[ -f "$ISO_MNT/web/index.php" ]] || { echo 'Не найден /web/index.php в Additional.iso.' >&2; exit 35; }
[[ -f "$ISO_MNT/web/dump.sql" ]] || { echo 'Не найден /web/dump.sql в Additional.iso.' >&2; exit 36; }
mkdir -p /var/www/html
cp -an "$ISO_MNT/web/". /var/www/html/
# The ISO copy is authoritative for the site entry point; write the exam DB settings into it.
cp -f "$ISO_MNT/web/index.php" /var/www/html/index.php
php_index=/var/www/html/index.php
perl -0pi -e '
  s/(\$servername\s*=\s*)["\x27][^"\x27]*["\x27]/${1}"localhost"/g;
  s/(\$username\s*=\s*)["\x27][^"\x27]*["\x27]/${1}"web"/g;
  s/(\$password\s*=\s*)["\x27][^"\x27]*["\x27]/${1}"P\@ssw0rd"/g;
  s/(\$dbname\s*=\s*)["\x27][^"\x27]*["\x27]/${1}"webdb"/g;
' "$php_index"
grep -qE '\$servername[[:space:]]*=[[:space:]]*"localhost"' "$php_index"
grep -qE '\$username[[:space:]]*=[[:space:]]*"web"' "$php_index"
grep -qE '\$password[[:space:]]*=[[:space:]]*"P@ssw0rd"' "$php_index"
grep -qE '\$dbname[[:space:]]*=[[:space:]]*"webdb"' "$php_index"
php -l "$php_index" >/dev/null

DBCLI="$(command -v mariadb || command -v mysql)"
"$DBCLI" -uroot <<SQL
CREATE DATABASE IF NOT EXISTS webdb CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS 'web'@'localhost' IDENTIFIED BY '$LAB_PASSWORD';
ALTER USER 'web'@'localhost' IDENTIFIED BY '$LAB_PASSWORD';
GRANT ALL PRIVILEGES ON webdb.* TO 'web'@'localhost';
CREATE USER IF NOT EXISTS 'web'@'127.0.0.1' IDENTIFIED BY '$LAB_PASSWORD';
ALTER USER 'web'@'127.0.0.1' IDENTIFIED BY '$LAB_PASSWORD';
GRANT ALL PRIVILEGES ON webdb.* TO 'web'@'127.0.0.1';
FLUSH PRIVILEGES;
SQL
if [[ -f "$ISO_MNT/web/dump.sql" ]]; then
  tables="$("$DBCLI" -N -uroot -e 'SHOW TABLES FROM webdb' | wc -l)"
  if [[ "$tables" -eq 0 ]]; then "$DBCLI" -uroot webdb < "$ISO_MNT/web/dump.sql"; fi
fi
chown -R apache:apache /var/www/html 2>/dev/null || chown -R www-data:www-data /var/www/html
systemctl restart mariadb httpd
if systemctl is-active --quiet firewalld 2>/dev/null; then
  firewall-cmd --permanent --add-service=http >/dev/null
  firewall-cmd --permanent --add-service=nfs >/dev/null
  firewall-cmd --permanent --add-service=rpc-bind >/dev/null
  firewall-cmd --permanent --add-service=mountd >/dev/null
  firewall-cmd --reload >/dev/null
fi
