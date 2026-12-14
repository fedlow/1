#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
source "$ROOT_DIR/lib/common.sh"
need_root
check_remote_ip() {
  local node="$1" address="$2"
  remote_run "$node" "ip -o -4 address show | grep -Fq '$address'"
  printf '%s: адрес %s OK\n' "$node" "$address"
}
for node in ISP HQ-RTR BR-RTR HQ-SRV BR-SRV; do
  remote_run "$node" true >/dev/null
  printf '%s: SSH/2026 OK\n' "$node"
done
check_remote_ip ISP '172.16.1.1/28'
check_remote_ip ISP '172.16.2.1/28'
check_remote_ip HQ-RTR '172.16.1.2/28'
check_remote_ip HQ-RTR '192.168.1.1/27'
check_remote_ip HQ-RTR '192.168.2.1/28'
check_remote_ip HQ-RTR '192.168.3.1/29'
check_remote_ip BR-RTR '172.16.2.2/28'
check_remote_ip BR-RTR '192.168.4.1/28'
check_remote_ip HQ-SRV '192.168.1.2/27'
check_remote_ip BR-SRV '192.168.4.2/28'
ip -o -4 address show | grep -Fq '192.168.2.2/28' || die 'HQ-CLI: не найден адрес VLAN 200 192.168.2.2/28.'
echo 'HQ-CLI: адрес VLAN 200 OK'
remote_run HQ-RTR 'ip -o -4 address show | grep -Fq "10.10.10.1/30" && sudo -n vtysh -c "show ip ospf neighbor" | grep -qi Full'
remote_run BR-RTR 'ip -o -4 address show | grep -Fq "10.10.10.2/30" && sudo -n vtysh -c "show ip ospf neighbor" | grep -qi Full'
echo 'Модуль 1: базовые сетевые smoke-тесты пройдены. Это не заменяет сверку с оценочным листом.'
