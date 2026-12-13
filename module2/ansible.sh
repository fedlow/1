#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT_DIR/lib/common.sh"
need_root

# Dedicated Ansible keypair is generated on BR-SRV, where Ansible runs.
remote_run BR-SRV 'sudo -n bash -c "install -d -m 0700 /root/.ssh; test -s /root/.ssh/ansible_ed25519 || ssh-keygen -q -t ed25519 -N \"\" -f /root/.ssh/ansible_ed25519 -C ansible-br-srv"'
ANSIBLE_PUB="$(remote_run BR-SRV 'sudo -n cat /root/.ssh/ansible_ed25519.pub')"
[[ "$ANSIBLE_PUB" == ssh-ed25519* ]] || die 'Не удалось получить публичный Ansible-ключ BR-SRV.'

add_pubkey_remote() {
  local node="$1" user="$2"
  remote_root_text "$node" "install -d -o $user -g $user -m 0700 /home/$user/.ssh
 touch /home/$user/.ssh/authorized_keys
 grep -qxF '$ANSIBLE_PUB' /home/$user/.ssh/authorized_keys || echo '$ANSIBLE_PUB' >> /home/$user/.ssh/authorized_keys
 chown $user:$user /home/$user/.ssh/authorized_keys
 chmod 0600 /home/$user/.ssh/authorized_keys"
}
add_pubkey_remote HQ-SRV sshuser
add_pubkey_remote HQ-RTR net_admin
add_pubkey_remote BR-RTR net_admin

# HQ-CLI is local to this run; Ansible reaches it on TCP/2026 over Host-Only.
install -d -o sshuser -g sshuser -m 0700 /home/sshuser/.ssh
touch /home/sshuser/.ssh/authorized_keys
grep -qxF "$ANSIBLE_PUB" /home/sshuser/.ssh/authorized_keys || printf '%s\n' "$ANSIBLE_PUB" >> /home/sshuser/.ssh/authorized_keys
chown sshuser:sshuser /home/sshuser/.ssh/authorized_keys
chmod 0600 /home/sshuser/.ssh/authorized_keys

remote_root_text BR-SRV "mkdir -p /etc/ansible; cat > /etc/ansible/ansible.cfg <<'CFG'
[defaults]
inventory = /etc/ansible/hosts
host_key_checking = False
private_key_file = /root/.ssh/ansible_ed25519
interpreter_python = auto_silent
deprecation_warnings = False
retry_files_enabled = False
forks = 10
CFG
cat > /etc/ansible/hosts <<'INV'
[servers]
hq-srv ansible_host=192.168.1.2 ansible_user=sshuser ansible_port=2026
hq-cli ansible_host=192.168.56.105 ansible_user=sshuser ansible_port=2026

[routers]
hq-rtr ansible_host=192.168.1.1 ansible_user=net_admin ansible_port=2026
br-rtr ansible_host=192.168.4.1 ansible_user=net_admin ansible_port=2026

[all:vars]
ansible_ssh_private_key_file=/root/.ssh/ansible_ed25519
ansible_ssh_common_args='-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null'
INV
chmod 0600 /etc/ansible/ansible.cfg /etc/ansible/hosts
command -v ansible >/dev/null 2>&1 || { if command -v dnf >/dev/null 2>&1; then dnf -y install ansible-core; else apt-get update -qq && apt-get install -y ansible; fi; }
ansible all -m ping -o"
