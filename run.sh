#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$ROOT_DIR/lib/common.sh"
need_root

ACTION="${1:-}"
case "$ACTION" in
  ssh|1|2|3) ;;
  *)
    echo 'Использование: bash run.sh ssh | 1 | 2 | 3' >&2
    echo 'Либо запусти интерактивное меню: bash menu.sh' >&2
    exit 2
    ;;
esac

if [[ "$ACTION" != ssh ]]; then
  case "$ACTION" in
    1) [[ -f "$ROOT_DIR/module1/verify.sh" ]] || die 'Не установлен комплект overlay. Установи DEMO2026-automation-overlay.zip и повтори запуск.' ;;
    2) [[ -f "$ROOT_DIR/module2/verify.sh" ]] || die 'Не установлен комплект overlay. Установи DEMO2026-automation-overlay.zip и повтори запуск.' ;;
    3) [[ -f "$ROOT_DIR/module3/apply.sh" && -f "$ROOT_DIR/module3/verify.sh" ]] || die 'Не установлен комплект overlay. Установи DEMO2026-automation-overlay.zip и повтори запуск.' ;;
  esac
fi

stamp="$(date +%Y%m%d-%H%M%S)"
mkdir -p "$ROOT_DIR/logs"
log_name="$ACTION"
exec > >(tee -a "$ROOT_DIR/logs/${log_name}-$stamp.log") 2>&1
trap 'rc=$?; echo "Ошибка на строке $LINENO (код $rc). Журнал: $ROOT_DIR/logs/${log_name}-$stamp.log" >&2; exit "$rc"' ERR

bash "$ROOT_DIR/tests/syntax-check.sh"
echo "===== ЭТАП 1: ПОДГОТОВКА И ПРОВЕРКА SSH/2026 ====="
bash "$ROOT_DIR/bootstrap-ssh.sh"
if [[ "$ACTION" == ssh ]]; then
  echo "SSH/2026 подготовлен и проверен. Журнал: $ROOT_DIR/logs/${log_name}-$stamp.log"
  exit 0
fi
echo "===== ЭТАП 2: МОДУЛЬ $ACTION ====="
case "$ACTION" in
  1)
    bash "$ROOT_DIR/module1/apply.sh"
    bash "$ROOT_DIR/module1/verify.sh"
    ;;
  2)
    bash "$ROOT_DIR/module2/apply.sh"
    bash "$ROOT_DIR/verify.sh"
    ;;
  3)
    bash "$ROOT_DIR/module3/apply.sh"
    bash "$ROOT_DIR/module3/verify.sh"
    ;;
esac
echo "Готово. Журнал: $ROOT_DIR/logs/${log_name}-$stamp.log"
