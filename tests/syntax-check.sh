#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

# Сначала синтаксис каждого сценария.
while IFS= read -r -d '' script; do
  bash -n "$script"
done < <(find "$ROOT_DIR" -type f -name '*.sh' -print0)

# Управляющий канал — TCP/2026; ключ создаётся на HQ-CLI и ставится на доступные узлы.
grep -Fqx 'SSH_PORT="2026"' "$ROOT_DIR/config/inventory.env"
grep -Fq 'ssh-keygen' "$ROOT_DIR/bootstrap-ssh.sh"
grep -Fq 'ssh-copy-id' "$ROOT_DIR/bootstrap-ssh.sh"
! grep -Eq 'sshpass|-[pP][[:space:]]+22|BOOTSTRAP_PORT="22"' "$ROOT_DIR/bootstrap-ssh.sh" "$ROOT_DIR/config/inventory.env"
grep -Fqx 'HQ_SRV_HOST="192.168.56.108"' "$ROOT_DIR/config/inventory.env"
grep -Fqx 'BR_SRV_HOST="192.168.56.109"' "$ROOT_DIR/config/inventory.env"

# Все сценарии и точки входа модулей 1 и 2 должны присутствовать.
test -s "$ROOT_DIR/module1/apply.sh"
test -s "$ROOT_DIR/module1/apply-remote.sh"
test -s "$ROOT_DIR/module1/verify.sh"
test -s "$ROOT_DIR/module2/apply.sh"
test -s "$ROOT_DIR/module2/verify.sh"
test -s "$ROOT_DIR/verify.sh"

# Защита от ложного запуска неподготовленного модуля 3.
grep -Fq 'Модуль 3 пока не автоматизирован' "$ROOT_DIR/run.sh"
grep -Fq 'Модуль 3 — пока не готов к автоматическому запуску' "$ROOT_DIR/menu.sh"

# Критические регрессионные проверки заданий модулей 1 и 2.
grep -Fq 'allow-transfer { 192.168.4.2; };' "$ROOT_DIR/module1/apply-remote.sh"
grep -Fq 'option domain-name-servers 192.168.1.2;' "$ROOT_DIR/module1/apply-remote.sh"
grep -Fq 'ensure_isp_routes' "$ROOT_DIR/module1/apply-remote.sh"
grep -Fq '192.168.4.0/28 172.16.2.2' "$ROOT_DIR/module1/apply-remote.sh"
grep -Fq 'systemctl restart dhcpd' "$ROOT_DIR/module1/apply-remote.sh"
grep -Fq '192.168.4.2;' "$ROOT_DIR/module2/hq-rtr.sh"
grep -Fq 'ping -c 3 -W 2 192.168.1.2' "$ROOT_DIR/module1/verify.sh"
grep -Fq 'getent ahostsv4 github.com' "$ROOT_DIR/module1/verify.sh"
grep -Fq 'mdadm --create /dev/md0' "$ROOT_DIR/module2/hq-srv.sh"
grep -Fq '/dev/md0 /raid ext4 defaults 0 0' "$ROOT_DIR/module2/hq-srv.sh"
grep -Fq 'nfs auto 0 0' "$ROOT_DIR/module2/hq-cli.sh"
grep -Fq 'server 172.16.1.1 iburst' "$ROOT_DIR/module2/hq-cli.sh"
grep -Fq 'ansible_port=2026' "$ROOT_DIR/module2/ansible.sh"

echo 'Bash syntax and repository invariants: OK'
