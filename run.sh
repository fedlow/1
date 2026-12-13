#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$ROOT_DIR/lib/common.sh"
need_root

stamp="$(date +%Y%m%d-%H%M%S)"
exec > >(tee -a "$ROOT_DIR/logs/run-$stamp.log") 2>&1
trap 'rc=$?; echo "Ошибка на строке $LINENO (код $rc). Журнал: $ROOT_DIR/logs/run-$stamp.log" >&2; exit "$rc"' ERR

bash "$ROOT_DIR/tests/syntax-check.sh"
bash "$ROOT_DIR/bootstrap-ssh.sh"
bash "$ROOT_DIR/module1/apply.sh"
bash "$ROOT_DIR/module2/apply.sh"
bash "$ROOT_DIR/verify.sh"
printf '\nГотово. Журнал: %s\n' "$ROOT_DIR/logs/run-$stamp.log"
