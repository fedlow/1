#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
while IFS= read -r -d '' f; do
  bash -n "$f"
done < <(find "$ROOT_DIR" -type f -name '*.sh' -print0)

# Central management is key-only SSH/2026 over Host-Only; never fall back to TCP/22.
grep -q '^SSH_PORT="2026"

# Regression checks for previously fixed setup failures.
grep -Fq 'P\@ssw0rd' "$ROOT_DIR/module2/hq-srv.sh"
grep -q 'install_pkg docker-ce docker-ce-cli' "$ROOT_DIR/module2/br-srv.sh"
grep -q 'install_pkg docker-compose' "$ROOT_DIR/module2/br-srv.sh"
grep -q 'use_fully_qualified_names = False' "$ROOT_DIR/module2/hq-cli.sh"
grep -q 'sss_cache -E' "$ROOT_DIR/module2/hq-cli.sh"
grep -q 'chmod 0440 /etc/sudoers.d/hq' "$ROOT_DIR/module2/hq-cli.sh"
grep -q 'systemctl restart samba' "$ROOT_DIR/module2/br-srv.sh"
grep -Fq 'allow-transfer { 192.168.4.2; };' "$ROOT_DIR/module1/apply-remote.sh"
grep -Fq 'ipv4.dns "192.168.1.2 192.168.4.2"' "$ROOT_DIR/module2/br-srv.sh"

# Task 1: DHCP advertises Samba AD DNS on BR-SRV.
grep -q 'option domain-name-servers 192.168.4.2;' "$ROOT_DIR/module1/apply-remote.sh"

# Task 2: clean deployments create RAID0 directly on the two empty extra disks.
grep -Fq 'mdadm --create /dev/md0 --verbose --level=0 --raid-devices=2 "${clean[0]}" "${clean[1]}" --run' "$ROOT_DIR/module2/hq-srv.sh"
grep -Fq '/dev/md0 /raid ext4 defaults 0 0' "$ROOT_DIR/module2/hq-srv.sh"

# Task 3: NFS export and client mount use the HQ-CLI VLAN 200 network.
grep -Fq "NFS_NET='192.168.2.0/28'" "$ROOT_DIR/module2/hq-srv.sh"
grep -Fq 'nfs auto 0 0' "$ROOT_DIR/module2/hq-cli.sh"
grep -Fq 'install_pkg nfs4-acl-tools nfs-utils' "$ROOT_DIR/module2/hq-srv.sh"

# Task 4: ISP is stratum 5; clients disable built-in pools and use the correct ISP interface.
grep -Fq 'pool pool.ntp.org iburst prefer minstratum 4' "$ROOT_DIR/module2/isp.sh"
grep -Fq 'local stratum 5' "$ROOT_DIR/module2/isp.sh"
grep -Fq "upstream='172.16.1.1'" "$ROOT_DIR/module2/hq-srv.sh"
grep -Fq 'print "server " upstream " iburst"' "$ROOT_DIR/module2/hq-srv.sh"
grep -Fq 'server 172.16.1.1 iburst' "$ROOT_DIR/module2/hq-cli.sh"
grep -Fq 'server 172.16.1.1 iburst' "$ROOT_DIR/module2/hq-rtr.sh"
grep -Fq 'server 172.16.2.1 iburst' "$ROOT_DIR/module2/br-rtr.sh"
grep -Fq 'server 172.16.2.1 iburst' "$ROOT_DIR/module2/br-srv.sh"
grep -Fq '# disabled default NTP source:' "$ROOT_DIR/module2/hq-srv.sh"
grep -Fq "sed -ri '/^[[:space:]]*(pool|server)[[:space:]]/" "$ROOT_DIR/module2/hq-cli.sh"
grep -Fq 'disabled by module2 NTP:' "$ROOT_DIR/module2/br-rtr.sh"
grep -Fq "sed -ri '/^[[:space:]]*(pool|server)[[:space:]]/" "$ROOT_DIR/module2/br-srv.sh"

# Generated firewall and BIND configuration invariants.
grep -Fq 'oifname "enp0s3" masquerade;' "$ROOT_DIR/module1/apply-remote.sh"
grep -Fq 'nft -c -f "$f"' "$ROOT_DIR/module1/apply-remote.sh"
grep -Fq 'install -d -o root -g named -m 0770 /var/named' "$ROOT_DIR/module1/apply-remote.sh"

# Topology invariants: no BR-FW and no accidental alternate address plan.
! grep -Rqi 'BR-FW' "$ROOT_DIR/config" "$ROOT_DIR/lib" "$ROOT_DIR/module1" "$ROOT_DIR/module2" "$ROOT_DIR/bootstrap-ssh.sh" "$ROOT_DIR/run.sh" "$ROOT_DIR/verify.sh"
! grep -RIEq '192\.168\.(100|200|99)\.|172\.16\.3\.[156]' "$ROOT_DIR/config" "$ROOT_DIR/lib" "$ROOT_DIR/module1" "$ROOT_DIR/module2"
# The HQ-CLI setup installs LibreOffice and the ready commission DOCX on the user's desktop.
grep -Fq 'module2/hq-cli-desktop.sh' "$ROOT_DIR/module2/hq-cli.sh"
grep -Fq 'dnf_install libreoffice --allowerasing' "$ROOT_DIR/module2/hq-cli-desktop.sh"
grep -Fq 'dnf_install libreoffice-writer libreoffice-filters --allowerasing' "$ROOT_DIR/module2/hq-cli-desktop.sh"
grep -Fq 'REPORT_URL=' "$ROOT_DIR/module2/hq-cli-desktop.sh"
grep -Fq 'word/document.xml' "$ROOT_DIR/module2/hq-cli-desktop.sh"
echo 'Bash syntax and package invariants: OK'
 "$ROOT_DIR/config/inventory.env"
grep -q '^ISP_HOST="192.168.56.100"

# Regression checks for previously fixed setup failures.
grep -Fq 'P\@ssw0rd' "$ROOT_DIR/module2/hq-srv.sh"
grep -q 'install_pkg docker-ce docker-ce-cli' "$ROOT_DIR/module2/br-srv.sh"
grep -q 'install_pkg docker-compose' "$ROOT_DIR/module2/br-srv.sh"
grep -q 'use_fully_qualified_names = False' "$ROOT_DIR/module2/hq-cli.sh"
grep -q 'sss_cache -E' "$ROOT_DIR/module2/hq-cli.sh"
grep -q 'chmod 0440 /etc/sudoers.d/hq' "$ROOT_DIR/module2/hq-cli.sh"
grep -q 'systemctl restart samba' "$ROOT_DIR/module2/br-srv.sh"
grep -Fq 'allow-transfer { 192.168.4.2; };' "$ROOT_DIR/module1/apply-remote.sh"
grep -Fq 'ipv4.dns "192.168.1.2 192.168.4.2"' "$ROOT_DIR/module2/br-srv.sh"

# Task 1: DHCP advertises Samba AD DNS on BR-SRV.
grep -q 'option domain-name-servers 192.168.4.2;' "$ROOT_DIR/module1/apply-remote.sh"

# Task 2: clean deployments create RAID0 directly on the two empty extra disks.
grep -Fq 'mdadm --create /dev/md0 --verbose --level=0 --raid-devices=2 "${clean[0]}" "${clean[1]}" --run' "$ROOT_DIR/module2/hq-srv.sh"
grep -Fq '/dev/md0 /raid ext4 defaults 0 0' "$ROOT_DIR/module2/hq-srv.sh"

# Task 3: NFS export and client mount use the HQ-CLI VLAN 200 network.
grep -Fq "NFS_NET='192.168.2.0/28'" "$ROOT_DIR/module2/hq-srv.sh"
grep -Fq 'nfs auto 0 0' "$ROOT_DIR/module2/hq-cli.sh"
grep -Fq 'install_pkg nfs4-acl-tools nfs-utils' "$ROOT_DIR/module2/hq-srv.sh"

# Task 4: ISP is stratum 5; clients disable built-in pools and use the correct ISP interface.
grep -Fq 'pool pool.ntp.org iburst prefer minstratum 4' "$ROOT_DIR/module2/isp.sh"
grep -Fq 'local stratum 5' "$ROOT_DIR/module2/isp.sh"
grep -Fq "upstream='172.16.1.1'" "$ROOT_DIR/module2/hq-srv.sh"
grep -Fq 'print "server " upstream " iburst"' "$ROOT_DIR/module2/hq-srv.sh"
grep -Fq 'server 172.16.1.1 iburst' "$ROOT_DIR/module2/hq-cli.sh"
grep -Fq 'server 172.16.1.1 iburst' "$ROOT_DIR/module2/hq-rtr.sh"
grep -Fq 'server 172.16.2.1 iburst' "$ROOT_DIR/module2/br-rtr.sh"
grep -Fq 'server 172.16.2.1 iburst' "$ROOT_DIR/module2/br-srv.sh"
grep -Fq '# disabled default NTP source:' "$ROOT_DIR/module2/hq-srv.sh"
grep -Fq "sed -ri '/^[[:space:]]*(pool|server)[[:space:]]/" "$ROOT_DIR/module2/hq-cli.sh"
grep -Fq 'disabled by module2 NTP:' "$ROOT_DIR/module2/br-rtr.sh"
grep -Fq "sed -ri '/^[[:space:]]*(pool|server)[[:space:]]/" "$ROOT_DIR/module2/br-srv.sh"

# Generated firewall and BIND configuration invariants.
grep -Fq 'oifname "enp0s3" masquerade;' "$ROOT_DIR/module1/apply-remote.sh"
grep -Fq 'nft -c -f "$f"' "$ROOT_DIR/module1/apply-remote.sh"
grep -Fq 'install -d -o root -g named -m 0770 /var/named' "$ROOT_DIR/module1/apply-remote.sh"

# Topology invariants: no BR-FW and no accidental alternate address plan.
! grep -Rqi 'BR-FW' "$ROOT_DIR/config" "$ROOT_DIR/lib" "$ROOT_DIR/module1" "$ROOT_DIR/module2" "$ROOT_DIR/bootstrap-ssh.sh" "$ROOT_DIR/run.sh" "$ROOT_DIR/verify.sh"
! grep -RIEq '192\.168\.(100|200|99)\.|172\.16\.3\.[156]' "$ROOT_DIR/config" "$ROOT_DIR/lib" "$ROOT_DIR/module1" "$ROOT_DIR/module2"
# The HQ-CLI setup installs LibreOffice and the ready commission DOCX on the user's desktop.
grep -Fq 'module2/hq-cli-desktop.sh' "$ROOT_DIR/module2/hq-cli.sh"
grep -Fq 'dnf_install libreoffice --allowerasing' "$ROOT_DIR/module2/hq-cli-desktop.sh"
grep -Fq 'dnf_install libreoffice-writer libreoffice-filters --allowerasing' "$ROOT_DIR/module2/hq-cli-desktop.sh"
grep -Fq 'REPORT_URL=' "$ROOT_DIR/module2/hq-cli-desktop.sh"
grep -Fq 'word/document.xml' "$ROOT_DIR/module2/hq-cli-desktop.sh"
echo 'Bash syntax and package invariants: OK'
 "$ROOT_DIR/config/inventory.env"
! grep -Eq 'BOOTSTRAP_PORT="22"' "$ROOT_DIR/config/inventory.env"
! grep -Eq 'sshpass|-[pP] 22|2026.*22|22.*2026' "$ROOT_DIR/bootstrap-ssh.sh"
grep -Fq 'prepare-local-key.sh' "$ROOT_DIR/bootstrap-ssh.sh"
grep -q 'ansible_port=2026' "$ROOT_DIR/module2/ansible.sh"
grep -Fq 'prepare-local-key.sh' "$ROOT_DIR/bootstrap-ssh.sh"
grep -Fq 'bash "$ROOT_DIR/run.sh" ssh' "$ROOT_DIR/menu.sh"
grep -Fq 'bash "$ROOT_DIR/run.sh" "$module"' "$ROOT_DIR/menu.sh"
grep -Fq 'if [[ "$ACTION" == ssh ]]' "$ROOT_DIR/run.sh"

# Regression checks for previously fixed setup failures.
grep -Fq 'P\@ssw0rd' "$ROOT_DIR/module2/hq-srv.sh"
grep -q 'install_pkg docker-ce docker-ce-cli' "$ROOT_DIR/module2/br-srv.sh"
grep -q 'install_pkg docker-compose' "$ROOT_DIR/module2/br-srv.sh"
grep -q 'use_fully_qualified_names = False' "$ROOT_DIR/module2/hq-cli.sh"
grep -q 'sss_cache -E' "$ROOT_DIR/module2/hq-cli.sh"
grep -q 'chmod 0440 /etc/sudoers.d/hq' "$ROOT_DIR/module2/hq-cli.sh"
grep -q 'systemctl restart samba' "$ROOT_DIR/module2/br-srv.sh"
grep -Fq 'allow-transfer { 192.168.4.2; };' "$ROOT_DIR/module1/apply-remote.sh"
grep -Fq 'ipv4.dns "192.168.1.2 192.168.4.2"' "$ROOT_DIR/module2/br-srv.sh"

# Task 1: DHCP advertises Samba AD DNS on BR-SRV.
grep -q 'option domain-name-servers 192.168.4.2;' "$ROOT_DIR/module1/apply-remote.sh"

# Task 2: clean deployments create RAID0 directly on the two empty extra disks.
grep -Fq 'mdadm --create /dev/md0 --verbose --level=0 --raid-devices=2 "${clean[0]}" "${clean[1]}" --run' "$ROOT_DIR/module2/hq-srv.sh"
grep -Fq '/dev/md0 /raid ext4 defaults 0 0' "$ROOT_DIR/module2/hq-srv.sh"

# Task 3: NFS export and client mount use the HQ-CLI VLAN 200 network.
grep -Fq "NFS_NET='192.168.2.0/28'" "$ROOT_DIR/module2/hq-srv.sh"
grep -Fq 'nfs auto 0 0' "$ROOT_DIR/module2/hq-cli.sh"
grep -Fq 'install_pkg nfs4-acl-tools nfs-utils' "$ROOT_DIR/module2/hq-srv.sh"

# Task 4: ISP is stratum 5; clients disable built-in pools and use the correct ISP interface.
grep -Fq 'pool pool.ntp.org iburst prefer minstratum 4' "$ROOT_DIR/module2/isp.sh"
grep -Fq 'local stratum 5' "$ROOT_DIR/module2/isp.sh"
grep -Fq "upstream='172.16.1.1'" "$ROOT_DIR/module2/hq-srv.sh"
grep -Fq 'print "server " upstream " iburst"' "$ROOT_DIR/module2/hq-srv.sh"
grep -Fq 'server 172.16.1.1 iburst' "$ROOT_DIR/module2/hq-cli.sh"
grep -Fq 'server 172.16.1.1 iburst' "$ROOT_DIR/module2/hq-rtr.sh"
grep -Fq 'server 172.16.2.1 iburst' "$ROOT_DIR/module2/br-rtr.sh"
grep -Fq 'server 172.16.2.1 iburst' "$ROOT_DIR/module2/br-srv.sh"
grep -Fq '# disabled default NTP source:' "$ROOT_DIR/module2/hq-srv.sh"
grep -Fq "sed -ri '/^[[:space:]]*(pool|server)[[:space:]]/" "$ROOT_DIR/module2/hq-cli.sh"
grep -Fq 'disabled by module2 NTP:' "$ROOT_DIR/module2/br-rtr.sh"
grep -Fq "sed -ri '/^[[:space:]]*(pool|server)[[:space:]]/" "$ROOT_DIR/module2/br-srv.sh"

# Generated firewall and BIND configuration invariants.
grep -Fq 'oifname "enp0s3" masquerade;' "$ROOT_DIR/module1/apply-remote.sh"
grep -Fq 'nft -c -f "$f"' "$ROOT_DIR/module1/apply-remote.sh"
grep -Fq 'install -d -o root -g named -m 0770 /var/named' "$ROOT_DIR/module1/apply-remote.sh"

# Topology invariants: no BR-FW and no accidental alternate address plan.
! grep -Rqi 'BR-FW' "$ROOT_DIR/config" "$ROOT_DIR/lib" "$ROOT_DIR/module1" "$ROOT_DIR/module2" "$ROOT_DIR/bootstrap-ssh.sh" "$ROOT_DIR/run.sh" "$ROOT_DIR/verify.sh"
! grep -RIEq '192\.168\.(100|200|99)\.|172\.16\.3\.[156]' "$ROOT_DIR/config" "$ROOT_DIR/lib" "$ROOT_DIR/module1" "$ROOT_DIR/module2"
# The HQ-CLI setup installs LibreOffice and the ready commission DOCX on the user's desktop.
grep -Fq 'module2/hq-cli-desktop.sh' "$ROOT_DIR/module2/hq-cli.sh"
grep -Fq 'dnf_install libreoffice --allowerasing' "$ROOT_DIR/module2/hq-cli-desktop.sh"
grep -Fq 'dnf_install libreoffice-writer libreoffice-filters --allowerasing' "$ROOT_DIR/module2/hq-cli-desktop.sh"
grep -Fq 'REPORT_URL=' "$ROOT_DIR/module2/hq-cli-desktop.sh"
grep -Fq 'word/document.xml' "$ROOT_DIR/module2/hq-cli-desktop.sh"
echo 'Bash syntax and package invariants: OK'
