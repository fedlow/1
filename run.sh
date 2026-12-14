#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$ROOT_DIR/lib/common.sh"
need_root

MODULE="${1:-}"
case "$MODULE" in
  1|2|3) ;;
  *)
    echo 'Укажи один модуль: bash run.sh 1 | bash run.sh 2 | bash run.sh 3' >&2
    echo 'Модуль 2 выполняется на отдельном преднастроенном стенде; не запускай модули подряд на одном стенде.' >&2
    exit 2
    ;;
esac

case "$MODULE" in
  1) [[ -f "$ROOT_DIR/module1/verify.sh" ]] || die 'Не установлен комплект overlay. Установи DEMO2026-automation-overlay.zip и повтори запуск.' ;;
  2) [[ -f "$ROOT_DIR/module2/verify.sh" ]] || die 'Не установлен комплект overlay. Установи DEMO2026-automation-overlay.zip и повтори запуск.' ;;
  3) [[ -f "$ROOT_DIR/module3/apply.sh" && -f "$ROOT_DIR/module3/verify.sh" ]] || die 'Не установлен комплект overlay. Установи DEMO2026-automation-overlay.zip и повтори запуск.' ;;
esac

stamp="$(date +%Y%m%d-%H%M%S)"
mkdir -p "$ROOT_DIR/logs"
exec > >(tee -a "$ROOT_DIR/logs/module${MODULE}-$stamp.log") 2>&1
trap 'rc=$?; echo "Ошибка на строке $LINENO (код $rc). Журнал: $ROOT_DIR/logs/module${MODULE}-$stamp.log" >&2; exit "$rc"' ERR

bash "$ROOT_DIR/tests/syntax-check.sh"
echo "===== ЭТАП 1: ПОДГОТОВКА И ПРОВЕРКА SSH/2026 ====="
bash "$ROOT_DIR/bootstrap-ssh.sh"
echo "===== ЭТАП 2: МОДУЛЬ $MODULE ====="
case "$MODULE" in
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
echo "Готово. Журнал: $ROOT_DIR/logs/module${MODULE}-$stamp.log"
