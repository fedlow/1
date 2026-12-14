#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$ROOT_DIR/lib/common.sh"
need_root

pause() { printf '\nНажми Enter, чтобы вернуться в меню...'; read -r _ || true; }
run_action() {
  local title="$1"; shift
  printf '\n===== %s =====\n' "$title"
  set +e; "$@"; local rc=$?; set -e
  if (( rc == 0 )); then printf '\nГотово: %s\n' "$title"
  else printf '\nОШИБКА: %s (код %s). Журнал: %s/logs/\n' "$title" "$rc" "$ROOT_DIR"; fi
  pause
}
confirm_module() {
  local module="$1" answer
  case "$module" in
    1) echo 'Будут применены настройки первого стенда DEMO-2026.' ;;
    2) echo 'ВНИМАНИЕ: модуль 2 выполняется на отдельном преднастроенном стенде.'; echo 'Убедись, что запущен именно стенд модуля 2.' ;;
  esac
  read -r -p 'Продолжить? [y/N]: ' answer
  [[ "$answer" == y || "$answer" == Y || "$answer" == yes || "$answer" == YES ]]
}
run_module() {
  local module="$1"
  confirm_module "$module" || { echo 'Запуск отменён.'; pause; return 0; }
  run_action "Выполнение модуля $module" bash "$ROOT_DIR/run.sh" "$module"
}
verify_module() {
  local module="$1" script
  case "$module" in 1) script="$ROOT_DIR/module1/verify.sh";; 2) script="$ROOT_DIR/module2/verify.sh";; *) echo 'Проверка модуля 3 пока не реализована.'; pause; return 1;; esac
  [[ -f "$script" ]] || { echo "Не найден сценарий проверки: $script"; pause; return 1; }
  run_action "Проверка модуля $module" bash "$script"
}
show_logs() {
  local files=() choice
  shopt -s nullglob; files=("$ROOT_DIR"/logs/*.log); shopt -u nullglob
  if (( ${#files[@]} == 0 )); then echo 'Журналов пока нет.'; pause; return; fi
  mapfile -t files < <(find "$ROOT_DIR/logs" -maxdepth 1 -type f -name '*.log' -printf '%T@ %p\n' | sort -nr | cut -d' ' -f2-)
  local i
  for i in "${!files[@]}"; do printf '  %d) %s\n' "$((i+1))" "$(basename "${files[$i]}")"; (( i >= 14 )) && break; done
  read -r -p 'Номер журнала (Enter — отмена): ' choice
  [[ "$choice" =~ ^[0-9]+$ ]] || return
  (( choice >= 1 && choice <= ${#files[@]} )) || { echo 'Неверный номер.'; pause; return; }
  less -R "${files[$((choice-1))]}" 2>/dev/null || tail -n 120 "${files[$((choice-1))]}"
  pause
}
show_inventory() {
  printf '\nУправляющий узел: HQ-CLI\nSSH: TCP/%s, ключевая аутентификация\n' "$SSH_PORT"
  printf '%-10s %-18s %-14s %s\n' 'ВМ' 'Адрес управления' 'Пользователь' 'Порт'
  printf '%-10s %-18s %-14s %s\n' ISP "$ISP_HOST" "$ISP_USER" "$SSH_PORT"
  printf '%-10s %-18s %-14s %s\n' HQ-RTR "$HQ_RTR_HOST" "$HQ_RTR_USER" "$SSH_PORT"
  printf '%-10s %-18s %-14s %s\n' BR-RTR "$BR_RTR_HOST" "$BR_RTR_USER" "$SSH_PORT"
  printf '%-10s %-18s %-14s %s\n' HQ-SRV "$HQ_SRV_HOST" "$HQ_SRV_USER" "$SSH_PORT"
  printf '%-10s %-18s %-14s %s\n' BR-SRV "$BR_SRV_HOST" "$BR_SRV_USER" "$SSH_PORT"
  echo 'Модули 2 и 3 требуют отдельных стендов; модуль 3 пока не автоматизирован.'
  pause
}
while true; do
  clear 2>/dev/null || true
  cat <<'MENU'
============================================================
              DEMO-2026 | УПРАВЛЕНИЕ СТЕНДОМ
============================================================
  1. Настройка и подготовка SSH/2026
  2. Выполнить модуль 1
  3. Выполнить модуль 2 (отдельный стенд)
  4. Модуль 3 — пока не готов к автоматическому запуску
  5. Проверка модуля 1 или 2
  6. Проверить Bash-синтаксис
  7. Обновить комплект из GitHub
  8. Просмотреть журналы
  9. Показать адреса и параметры ВМ
  10. Проверить доступность SSH/2026
  0. Выход
------------------------------------------------------------
MENU
  read -r -p 'Выбери действие: ' choice || exit 0
  case "$choice" in
    1) run_action 'Настройка SSH/2026' bash "$ROOT_DIR/run.sh" ssh ;;
    2) run_module 1 ;;
    3) run_module 2 ;;
    4) echo 'Модуль 3 не запускается: официальные задания не удалось получить и сверить.'; echo 'Не запускай фиктивный сценарий на экзаменационном стенде.'; pause ;;
    5) read -r -p 'Номер модуля [1/2]: ' module; case "$module" in 1|2) verify_module "$module";; *) echo 'Доступна проверка только модулей 1 и 2.'; pause;; esac ;;
    6) run_action 'Проверка Bash-синтаксиса' bash "$ROOT_DIR/tests/syntax-check.sh" ;;
    7) run_action 'Обновление из GitHub' git -C "$ROOT_DIR" pull --ff-only origin main ;;
    8) show_logs ;;
    9) show_inventory ;;
    10)
      for node in ISP HQ-RTR BR-RTR HQ-SRV BR-SRV; do
        host="$(node_host "$node")"; user="$(node_user "$node")"
        if ssh -i "$SSH_KEY_FILE" -p "$SSH_PORT" -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=4 -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$SSH_KNOWN_HOSTS" -o GlobalKnownHostsFile=/dev/null "$user@$host" true >/dev/null 2>&1; then
          printf '  %-8s OK   %s:%s\n' "$node" "$host" "$SSH_PORT"
        else printf '  %-8s НЕТ  %s:%s\n' "$node" "$host" "$SSH_PORT"; fi
      done
      pause ;;
    0) exit 0 ;;
    *) echo 'Неизвестный пункт.'; pause ;;
  esac
done
