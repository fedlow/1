#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$ROOT_DIR/lib/common.sh"
need_root

pause() {
  printf '\nНажми Enter, чтобы вернуться в меню...'
  read -r _ || true
}

run_action() {
  local title="$1"; shift
  printf '\n===== %s =====\n' "$title"
  set +e
  "$@"
  local rc=$?
  set -e
  if (( rc == 0 )); then
    printf '\nГотово: %s\n' "$title"
  else
    printf '\nОШИБКА: %s (код %s). Проверь сообщение выше и журнал в /root/netlab/logs/.\n' "$title" "$rc"
  fi
  pause
}

confirm_module() {
  local module="$1" answer
  case "$module" in
    2)
      echo 'ВНИМАНИЕ: модуль 2 выполняется на отдельном преднастроенном стенде.'
      echo 'Убедись, что сейчас запущены именно ВМ стенда модуля 2.' ;;
    3)
      echo 'ВНИМАНИЕ: модуль 3 использует отдельную адресацию и настройки.'
      echo 'Убедись, что сейчас запущены именно ВМ стенда модуля 3.' ;;
    1)
      echo 'Будут применены настройки первого стенда DEMO-2026.' ;;
  esac
  read -r -p 'Продолжить? [y/N]: ' answer
  case "$answer" in y|Y|yes|YES|Yes) return 0 ;; *) return 1 ;; esac
}

run_module() {
  local module="$1"
  if ! confirm_module "$module"; then
    echo 'Запуск отменён.'
    pause
    return 0
  fi
  run_action "Выполнение модуля $module" bash "$ROOT_DIR/run.sh" "$module"
}

verify_module() {
  local module="$1" script
  case "$module" in
    1) script="$ROOT_DIR/module1/verify.sh" ;;
    2) script="$ROOT_DIR/module2/verify.sh" ;;
    3) script="$ROOT_DIR/module3/verify.sh" ;;
    *) return 2 ;;
  esac
  [[ -f "$script" ]] || { echo "Не найден проверочный сценарий: $script"; pause; return 1; }
  run_action "Подготовка SSH и проверка модуля $module" bash -c '
    set -e
    bash "$1/bootstrap-ssh.sh"
    bash "$2"
  ' _ "$ROOT_DIR" "$script"
}

show_logs() {
  local files=() choice
  shopt -s nullglob
  files=("$ROOT_DIR"/logs/*.log)
  shopt -u nullglob
  if (( ${#files[@]} == 0 )); then
    echo 'Журналов пока нет.'
    pause
    return 0
  fi
  mapfile -t files < <(find "$ROOT_DIR/logs" -maxdepth 1 -type f -name '*.log' -printf '%T@ %p\n' | sort -nr | cut -d' ' -f2-)
  echo 'Последние журналы:'
  local i
  for i in "${!files[@]}"; do
    printf '  %d) %s\n' "$((i+1))" "$(basename "${files[$i]}")"
    (( i >= 14 )) && break
  done
  read -r -p 'Номер журнала для просмотра (Enter — отмена): ' choice
  [[ "$choice" =~ ^[0-9]+$ ]] || return 0
  (( choice >= 1 && choice <= ${#files[@]} )) || { echo 'Неверный номер.'; pause; return 0; }
  less -R "${files[$((choice-1))]}" 2>/dev/null || tail -n 120 "${files[$((choice-1))]}"
  pause
}

show_inventory() {
  printf '\nУправляющий узел: HQ-CLI\nSSH: TCP/%s, только ключ\n' "$SSH_PORT"
  printf '\n%-10s %-18s %-14s %s\n' 'ВМ' 'Адрес управления' 'Пользователь' 'Порт'
  printf '%-10s %-18s %-14s %s\n' 'ISP' "$ISP_HOST" "$ISP_USER" "$SSH_PORT"
  printf '%-10s %-18s %-14s %s\n' 'HQ-RTR' "$HQ_RTR_HOST" "$HQ_RTR_USER" "$SSH_PORT"
  printf '%-10s %-18s %-14s %s\n' 'BR-RTR' "$BR_RTR_HOST" "$BR_RTR_USER" "$SSH_PORT"
  printf '%-10s %-18s %-14s %s\n' 'HQ-SRV' "$HQ_SRV_HOST" "$HQ_SRV_USER" "$SSH_PORT"
  printf '%-10s %-18s %-14s %s\n' 'BR-SRV' "$BR_SRV_HOST" "$BR_SRV_USER" "$SSH_PORT"
  printf '%-10s %-18s %-14s %s\n' 'HQ-CLI' 'localhost' "$HQ_CLI_USER" "$SSH_PORT"
  printf '\nМодули 2 и 3 требуют своих отдельных адресаций и стендов.\n'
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
  4. Выполнить модуль 3 (отдельный стенд)
  5. Проверка выбранного модуля
  6. Проверить Bash-синтаксис всех сценариев
  7. Обновить комплект из GitHub
  8. Просмотреть журналы запусков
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
    4) run_module 3 ;;
    5)
      echo 'Какой модуль проверить?'
      read -r -p 'Номер модуля [1/2/3]: ' module
      case "$module" in 1|2|3) verify_module "$module" ;; *) echo 'Неверный номер.'; pause ;; esac
      ;;
    6) run_action 'Проверка Bash-синтаксиса' bash "$ROOT_DIR/tests/syntax-check.sh" ;;
    7)
      if git -C "$ROOT_DIR" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
        run_action 'Обновление из GitHub' git -C "$ROOT_DIR" pull --ff-only origin main
      else
        echo 'Каталог не является Git-репозиторием. Обновление невозможно.'
        pause
      fi
      ;;
    8) show_logs ;;
    9) show_inventory ;;
    10)
      echo 'Проверка ключевого SSH-доступа по TCP/2026:'
      for node in ISP HQ-RTR BR-RTR HQ-SRV BR-SRV; do
        host="$(node_host "$node")"
        user="$(node_user "$node")"
        if ssh -i "$SSH_KEY_FILE" -p "$SSH_PORT" -o IdentitiesOnly=yes -o BatchMode=yes \
          -o ConnectTimeout=4 -o StrictHostKeyChecking=accept-new \
          -o UserKnownHostsFile="$SSH_KNOWN_HOSTS" -o GlobalKnownHostsFile=/dev/null \
          "$user@$host" 'true' >/dev/null 2>&1; then
          printf '  %-8s OK   %s:%s\n' "$node" "$host" "$SSH_PORT"
        else
          printf '  %-8s НЕТ  %s:%s\n' "$node" "$host" "$SSH_PORT"
        fi
      done
      pause
      ;;
    0) echo 'Выход.'; exit 0 ;;
    *) echo 'Неизвестный пункт меню.'; pause ;;
  esac
done
