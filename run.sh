#!/usr/bin/env bash
set -Eeuo pipefail
BASE="$(cd -- "$(dirname -- "$0")" && pwd)"
source "$BASE/lib/common.sh"
need_root

while true; do
  printf '\n1. Проверить модуль 1\n'
  printf '2. Безопасно исправить базовые параметры модуля 1\n'
  printf '3. Проверить модуль 2\n'
  printf '4. Проверить/запустить задание модуля 2 (1–11)\n'
  printf '5. Проверить SSH-доступ ко всем ВМ\n'
  printf '0. Выход\n'
  read -r -p '> ' choice
  case "$choice" in
    1) "$BASE/module1/audit.sh" ;;
    2) "$BASE/module1/repair.sh" ;;
    3) "$BASE/module2/audit.sh" ;;
    4) read -r -p 'Номер задания 1–11: ' n; "$BASE/module2/run-task.sh" "$n" ;;
    5)
      check_ssh ISP "$ISP_HOST" 22 root || true
      check_ssh HQ-RTR "$HQ_RTR_HOST" 22 "$SSH_USER_ROUTER" || true
      check_ssh BR-RTR "$BR_RTR_HOST" 22 "$SSH_USER_ROUTER" || true
      check_ssh HQ-SRV "$HQ_SRV_HOST" 2026 "$SSH_USER_SERVER" || true
      check_ssh BR-SRV "$BR_SRV_HOST" 2026 "$SSH_USER_SERVER" || true
      check_ssh HQ-CLI "$HQ_CLI_HOST" 22 root || true
      ;;
    0) exit 0 ;;
    *) warn "Неизвестный пункт" ;;
  esac
done
