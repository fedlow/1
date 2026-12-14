#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$ROOT_DIR/lib/common.sh"
need_root
ACTION="${1:-}"
case "$ACTION" in ssh|1|2) ;; 3) die 'Модуль 3 пока не автоматизирован: отсутствует сверенная официальная методичка.' ;; *) echo 'Использование: bash run.sh ssh | 1 | 2' >&2; exit 2;; esac
if [[ "$ACTION" == 1 ]]; then [[ -f "$ROOT_DIR/module1/verify.sh" ]] || die 'Не найден module1/verify.sh.'
elif [[ "$ACTION" == 2 ]]; then [[ -f "$ROOT_DIR/module2/verify.sh" ]] || die 'Не найден module2/verify.sh.'; fi
stamp="$(date +%Y%m%d-%H%M%S)"
mkdir -p "$ROOT_DIR/logs"
exec > >(tee -a "$ROOT_DIR/logs/${ACTION}-$stamp.log") 2>&1
trap 'rc=$?; echo "Ошибка на строке $LINENO (код $rc). Журнал: $ROOT_DIR/logs/$ACTION-$stamp.log" >&2; exit "$rc"' ERR
bash "$ROOT_DIR/tests/syntax-check.sh"
echo '===== ЭТАП 1: ПОДГОТОВКА И ПРОВЕРКА SSH/2026 ====='
bash "$ROOT_DIR/bootstrap-ssh.sh"
[[ "$ACTION" != ssh ]] || { echo "SSH/2026 готов."; exit 0; }
echo "===== ЭТАП 2: МОДУЛЬ $ACTION ====="
if [[ "$ACTION" == 1 ]]; then
  bash "$ROOT_DIR/module1/apply.sh"
  bash "$ROOT_DIR/module1/verify.sh"
else
  bash "$ROOT_DIR/module2/apply.sh"
  bash "$ROOT_DIR/module2/verify.sh"
fi
echo "Готово. Журнал: $ROOT_DIR/logs/$ACTION-$stamp.log"
