#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$ROOT_DIR/config/inventory.env"
command -v git >/dev/null 2>&1 || { echo 'Сначала установи git.' >&2; exit 1; }
DEST="${1:-$HOME/1}"
if [[ ! -d "$DEST/.git" ]]; then
  if [[ -e "$DEST" ]]; then echo "Каталог $DEST существует, но не является Git checkout. Укажи другой путь аргументом." >&2; exit 2; fi
  git clone "$GITHUB_REPO" "$DEST"
fi
mkdir -p "$DEST/module1-module2-automation"
# Do not upload transient runtime logs or this repository checkout itself.
find "$DEST/module1-module2-automation" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +
mkdir -p "$DEST/module1-module2-automation"
tar --exclude='./logs/*' --exclude='./.git' -cf - -C "$ROOT_DIR" . \
  | tar -xf - -C "$DEST/module1-module2-automation"
cd "$DEST"
git add module1-module2-automation
if git diff --cached --quiet; then
  echo 'Изменений для отправки нет.'
else
  git commit -m 'Add full Module 1 and Module 2 automation'
fi
git push origin HEAD
echo 'Комплект отправлен в GitHub.'
