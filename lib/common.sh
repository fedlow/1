#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=../config/inventory.env
source "$PROJECT_DIR/config/inventory.env"

SSH_OPTS=(
  -o BatchMode=yes
  -o IdentitiesOnly=yes
  -o StrictHostKeyChecking=accept-new
  -o ConnectTimeout=7
  -o ServerAliveInterval=10
)

say() { printf '%s\n' "$*"; }
ok()  { printf '[ OK ] %s\n' "$*"; }
warn(){ printf '[ !! ] %s\n' "$*"; }
fail(){ printf '[FAIL] %s\n' "$*"; }

need_root() {
  if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
    fail "Запусти скрипт от root на HQ-CLI."
    exit 1
  fi
}

ssh_run() {
  local host="$1" port="$2" user="$3"; shift 3
  ssh "${SSH_OPTS[@]}" -i "$SSH_KEY_FILE" -p "$port" \
    "$user@$host" "$@"
}

ssh_script() {
  local host="$1" port="$2" user="$3" script="$4"
  ssh "${SSH_OPTS[@]}" -i "$SSH_KEY_FILE" -p "$port" \
    "$user@$host" 'sudo -n bash -s' <<<"$script"
}

check_ssh() {
  local label="$1" host="$2" port="$3" user="$4"
  if ssh_run "$host" "$port" "$user" 'printf ready' >/dev/null 2>&1; then
    ok "$label"
    return 0
  fi
  warn "$label: SSH недоступен ($host:$port, $user)"
  return 1
}

detect_server_user() {
  local host="$1"
  if ssh_run "$host" "$SSH_PORT_SERVER" "$SSH_USER_SERVER" 'id -u' >/dev/null 2>&1; then
    printf '%s %s\n' "$SSH_PORT_SERVER" "$SSH_USER_SERVER"
  else
    printf '%s %s\n' "$SSH_PORT_DEFAULT" "$SSH_USER_ROOT"
  fi
}
