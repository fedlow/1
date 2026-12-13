#!/usr/bin/env bash
set -Eeuo pipefail

DESKTOP_USER="${DESKTOP_USER:-user}"
PASSWD_RECORD="$(getent passwd "$DESKTOP_USER" || true)"
[[ -n "$PASSWD_RECORD" ]] || { echo "Не найден локальный пользователь $DESKTOP_USER; отчёт на рабочий стол не установлен." >&2; exit 1; }
USER_HOME="$(cut -d: -f6 <<<"$PASSWD_RECORD")"
USER_GROUP="$(id -gn "$DESKTOP_USER")"

dnf_install() {
  if command -v systemctl >/dev/null 2>&1 && systemctl is-active --quiet dnfdaemon 2>/dev/null; then
    systemctl stop dnfdaemon >/dev/null 2>&1 || true
  fi
  dnf -y install "$@"
}

install_pkg() {
  if command -v dnf >/dev/null 2>&1; then
    dnf_install "$@"
  elif command -v apt-get >/dev/null 2>&1; then
    apt-get update -qq
    apt-get install -y "$@"
  else
    echo "Не найден поддерживаемый пакетный менеджер (dnf/apt-get)." >&2
    return 1
  fi
}

# LibreOffice is the GUI office suite used to open DOCX files on RED OS 8.
if ! command -v libreoffice >/dev/null 2>&1; then
  if command -v dnf >/dev/null 2>&1; then
    dnf_install libreoffice --allowerasing
  else
    install_pkg libreoffice-writer
  fi
fi
WRITER_DESKTOP_PATH="$(find /usr/share/applications -maxdepth 1 -type f -iname '*writer*.desktop' -print -quit 2>/dev/null)"
WRITER_ENTRY="${WRITER_DESKTOP_PATH##*/}"
if [[ -z "$WRITER_ENTRY" ]]; then
  if command -v dnf >/dev/null 2>&1; then
    dnf_install libreoffice-writer libreoffice-filters --allowerasing
  else
    install_pkg libreoffice-writer
  fi
  WRITER_DESKTOP_PATH="$(find /usr/share/applications -maxdepth 1 -type f -iname '*writer*.desktop' -print -quit 2>/dev/null)"
WRITER_ENTRY="${WRITER_DESKTOP_PATH##*/}"
fi
command -v libreoffice >/dev/null 2>&1 || { echo "Команда LibreOffice не найдена после установки." >&2; exit 1; }
[[ -n "$WRITER_ENTRY" ]] || { echo "Ярлык LibreOffice Writer не найден после установки." >&2; exit 1; }

command -v curl >/dev/null 2>&1 || install_pkg curl
command -v python3 >/dev/null 2>&1 || install_pkg python3

# Resolve the desktop using the user's XDG configuration; RED OS may localize it.
DESKTOP_DIR="$(su - "$DESKTOP_USER" -s /bin/bash -c 'xdg-user-dir DESKTOP' 2>/dev/null || true)"
case "$DESKTOP_DIR" in
  /*) ;;
  *) DESKTOP_DIR="" ;;
esac
if [[ -z "$DESKTOP_DIR" ]]; then
  if [[ -d "$USER_HOME/Рабочий стол" ]]; then
    DESKTOP_DIR="$USER_HOME/Рабочий стол"
  elif [[ -d "$USER_HOME/Desktop" ]]; then
    DESKTOP_DIR="$USER_HOME/Desktop"
  else
    DESKTOP_DIR="$USER_HOME/Рабочий стол"
  fi
fi
install -d -o "$DESKTOP_USER" -g "$USER_GROUP" -m 0755 "$DESKTOP_DIR"

REPORT_NAME="Отчет_DEMO-2026_для_комиссии.docx"
REPORT_PATH="$DESKTOP_DIR/$REPORT_NAME"
REPORT_URL='https://raw.githubusercontent.com/fedlow/1/main/reports/%D0%9E%D1%82%D1%87%D0%B5%D1%82_DEMO-2026_%D0%B4%D0%BB%D1%8F_%D0%BA%D0%BE%D0%BC%D0%B8%D1%81%D1%81%D0%B8%D0%B8.docx'
REPORT_TMP="$(mktemp "$DESKTOP_DIR/.demo-report.XXXXXX")"
cleanup() { rm -f "$REPORT_TMP"; }
trap cleanup EXIT

curl -fLsS --retry 3 --connect-timeout 15 "$REPORT_URL" -o "$REPORT_TMP"
python3 - "$REPORT_TMP" <<'PY'
import sys
import zipfile

path = sys.argv[1]
try:
    with zipfile.ZipFile(path) as archive:
        bad_member = archive.testzip()
        required = {"[Content_Types].xml", "word/document.xml"}
        missing = required.difference(archive.namelist())
        if bad_member:
            raise SystemExit(f"DOCX повреждён: {bad_member}")
        if missing:
            raise SystemExit(f"Это не DOCX, отсутствуют компоненты: {', '.join(sorted(missing))}")
except zipfile.BadZipFile:
    raise SystemExit("Загруженный файл не является корректным DOCX-архивом.")
PY

install -o "$DESKTOP_USER" -g "$USER_GROUP" -m 0644 "$REPORT_TMP" "$REPORT_PATH"
rm -f "$REPORT_TMP"
trap - EXIT

# Make DOCX open in Writer rather than in the archive manager.
if command -v xdg-mime >/dev/null 2>&1; then
  WRITER_ENTRY="$(find /usr/share/applications -maxdepth 1 -type f -iname '*writer*.desktop' -printf '%f\n' 2>/dev/null | head -n 1)"
  if [[ -n "$WRITER_ENTRY" ]]; then
    su - "$DESKTOP_USER" -s /bin/bash -c "xdg-mime default '$WRITER_ENTRY' application/vnd.openxmlformats-officedocument.wordprocessingml.document" || true
    su - "$DESKTOP_USER" -s /bin/bash -c "xdg-mime default '$WRITER_ENTRY' application/msword" || true
  fi
fi

echo "Отчёт DEMO-2026 установлен на рабочий стол: $REPORT_PATH"
echo "Редактор DOCX: $(command -v libreoffice)"
