#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
while IFS= read -r -d '' f; do
  bash -n "$f"
done < <(find "$ROOT_DIR" -type f -name '*.sh' -print0)

# Runtime connections and the Ansible inventory must use TCP/2026.
grep -q '^SSH_PORT="2026"grep -q 'ansible_port=2026' "$ROOT_DIR/module2/ansible.sh"
# Perl replacement must preserve the literal @ in the PHP DB password.
grep -Fq 'P\@ssw0rd' "$ROOT_DIR/module2/hq-srv.sh"
grep -q 'install_pkg docker-ce docker-ce-cli' "$ROOT_DIR/module2/br-srv.sh"
grep -q 'install_pkg docker-compose' "$ROOT_DIR/module2/br-srv.sh"
grep -q 'use_fully_qualified_names = False' "$ROOT_DIR/module2/hq-cli.sh"
grep -q 'sss_cache -E' "$ROOT_DIR/module2/hq-cli.sh"
grep -q 'chmod 0440 /etc/sudoers.d/hq' "$ROOT_DIR/module2/hq-cli.sh"
grep -q 'systemctl restart samba' "$ROOT_DIR/module2/br-srv.sh"
grep -q 'sed -ri' "$ROOT_DIR/module2/br-srv.sh"
# The generated ISP nftables rule must terminate the masquerade statement.
grep -Fq 'oifname "enp0s3" masquerade;' "$ROOT_DIR/module1/apply-remote.sh"
grep -Fq 'nft -c -f "$f"' "$ROOT_DIR/module1/apply-remote.sh"
grep -Fq 'install -d -o root -g named -m 0770 /var/named' "$ROOT_DIR/module1/apply-remote.sh"
! grep -Rqi 'BR-FW' "$ROOT_DIR/config" "$ROOT_DIR/lib" "$ROOT_DIR/module1" "$ROOT_DIR/module2" "$ROOT_DIR/bootstrap-ssh.sh" "$ROOT_DIR/run.sh" "$ROOT_DIR/verify.sh"
! grep -RIEq '192\.168\.(100|200|99)\.|172\.16\.3\.[156]' "$ROOT_DIR/config" "$ROOT_DIR/lib" "$ROOT_DIR/module1" "$ROOT_DIR/module2"
echo 'Bash syntax and package invariants: OK'
 "$ROOT_DIR/config/inventory.env"
grep -q '^HQ_SRV_BOOTSTRAP_PORT="22"grep -q 'ansible_port=2026' "$ROOT_DIR/module2/ansible.sh"
# Perl replacement must preserve the literal @ in the PHP DB password.
grep -Fq 'P\@ssw0rd' "$ROOT_DIR/module2/hq-srv.sh"
grep -q 'install_pkg docker-ce docker-ce-cli' "$ROOT_DIR/module2/br-srv.sh"
grep -q 'install_pkg docker-compose' "$ROOT_DIR/module2/br-srv.sh"
grep -q 'use_fully_qualified_names = False' "$ROOT_DIR/module2/hq-cli.sh"
grep -q 'sss_cache -E' "$ROOT_DIR/module2/hq-cli.sh"
grep -q 'chmod 0440 /etc/sudoers.d/hq' "$ROOT_DIR/module2/hq-cli.sh"
grep -q 'systemctl restart samba' "$ROOT_DIR/module2/br-srv.sh"
grep -q 'sed -ri' "$ROOT_DIR/module2/br-srv.sh"
# The generated ISP nftables rule must terminate the masquerade statement.
grep -Fq 'oifname "enp0s3" masquerade;' "$ROOT_DIR/module1/apply-remote.sh"
grep -Fq 'nft -c -f "$f"' "$ROOT_DIR/module1/apply-remote.sh"
grep -Fq 'install -d -o root -g named -m 0770 /var/named' "$ROOT_DIR/module1/apply-remote.sh"
! grep -Rqi 'BR-FW' "$ROOT_DIR/config" "$ROOT_DIR/lib" "$ROOT_DIR/module1" "$ROOT_DIR/module2" "$ROOT_DIR/bootstrap-ssh.sh" "$ROOT_DIR/run.sh" "$ROOT_DIR/verify.sh"
! grep -RIEq '192\.168\.(100|200|99)\.|172\.16\.3\.[156]' "$ROOT_DIR/config" "$ROOT_DIR/lib" "$ROOT_DIR/module1" "$ROOT_DIR/module2"
echo 'Bash syntax and package invariants: OK'
 "$ROOT_DIR/config/inventory.env"
grep -q '^BR_SRV_BOOTSTRAP_PORT="22"grep -q 'ansible_port=2026' "$ROOT_DIR/module2/ansible.sh"
# Perl replacement must preserve the literal @ in the PHP DB password.
grep -Fq 'P\@ssw0rd' "$ROOT_DIR/module2/hq-srv.sh"
grep -q 'install_pkg docker-ce docker-ce-cli' "$ROOT_DIR/module2/br-srv.sh"
grep -q 'install_pkg docker-compose' "$ROOT_DIR/module2/br-srv.sh"
grep -q 'use_fully_qualified_names = False' "$ROOT_DIR/module2/hq-cli.sh"
grep -q 'sss_cache -E' "$ROOT_DIR/module2/hq-cli.sh"
grep -q 'chmod 0440 /etc/sudoers.d/hq' "$ROOT_DIR/module2/hq-cli.sh"
grep -q 'systemctl restart samba' "$ROOT_DIR/module2/br-srv.sh"
grep -q 'sed -ri' "$ROOT_DIR/module2/br-srv.sh"
# The generated ISP nftables rule must terminate the masquerade statement.
grep -Fq 'oifname "enp0s3" masquerade;' "$ROOT_DIR/module1/apply-remote.sh"
grep -Fq 'nft -c -f "$f"' "$ROOT_DIR/module1/apply-remote.sh"
grep -Fq 'install -d -o root -g named -m 0770 /var/named' "$ROOT_DIR/module1/apply-remote.sh"
! grep -Rqi 'BR-FW' "$ROOT_DIR/config" "$ROOT_DIR/lib" "$ROOT_DIR/module1" "$ROOT_DIR/module2" "$ROOT_DIR/bootstrap-ssh.sh" "$ROOT_DIR/run.sh" "$ROOT_DIR/verify.sh"
! grep -RIEq '192\.168\.(100|200|99)\.|172\.16\.3\.[156]' "$ROOT_DIR/config" "$ROOT_DIR/lib" "$ROOT_DIR/module1" "$ROOT_DIR/module2"
echo 'Bash syntax and package invariants: OK'
 "$ROOT_DIR/config/inventory.env"
grep -q 'ansible_port=2026' "$ROOT_DIR/module2/ansible.sh"
# Perl replacement must preserve the literal @ in the PHP DB password.
grep -Fq 'P\@ssw0rd' "$ROOT_DIR/module2/hq-srv.sh"
grep -q 'install_pkg docker-ce docker-ce-cli' "$ROOT_DIR/module2/br-srv.sh"
grep -q 'install_pkg docker-compose' "$ROOT_DIR/module2/br-srv.sh"
grep -q 'use_fully_qualified_names = False' "$ROOT_DIR/module2/hq-cli.sh"
grep -q 'sss_cache -E' "$ROOT_DIR/module2/hq-cli.sh"
grep -q 'chmod 0440 /etc/sudoers.d/hq' "$ROOT_DIR/module2/hq-cli.sh"
grep -q 'systemctl restart samba' "$ROOT_DIR/module2/br-srv.sh"
grep -q 'sed -ri' "$ROOT_DIR/module2/br-srv.sh"
# The generated ISP nftables rule must terminate the masquerade statement.
grep -Fq 'oifname "enp0s3" masquerade;' "$ROOT_DIR/module1/apply-remote.sh"
grep -Fq 'nft -c -f "$f"' "$ROOT_DIR/module1/apply-remote.sh"
grep -Fq 'install -d -o root -g named -m 0770 /var/named' "$ROOT_DIR/module1/apply-remote.sh"
! grep -Rqi 'BR-FW' "$ROOT_DIR/config" "$ROOT_DIR/lib" "$ROOT_DIR/module1" "$ROOT_DIR/module2" "$ROOT_DIR/bootstrap-ssh.sh" "$ROOT_DIR/run.sh" "$ROOT_DIR/verify.sh"
! grep -RIEq '192\.168\.(100|200|99)\.|172\.16\.3\.[156]' "$ROOT_DIR/config" "$ROOT_DIR/lib" "$ROOT_DIR/module1" "$ROOT_DIR/module2"
echo 'Bash syntax and package invariants: OK'
