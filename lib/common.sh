#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$ROOT_DIR/config/inventory.env"
mkdir -p "$ROOT_DIR/logs" /root/.ssh

log() { printf '%s\n' "$*"; }
die() { log "ERROR: $*" >&2; exit 1; }
need_root() { [[ ${EUID:-$(id -u)} -eq 0 ]] || die "Запусти run.sh от root на HQ-CLI."; }

install_local_package() {
  local p="$1"
  if command -v dnf >/dev/null 2>&1; then dnf -y install "$p" >/dev/null
  elif command -v apt-get >/dev/null 2>&1; then apt-get update -qq && apt-get install -y "$p" >/dev/null
  else die "Не найден пакетный менеджер для установки $p"; fi
}

node_host() {
  case "$1" in
    ISP) printf '%s' "$ISP_HOST";;
    HQ-RTR) printf '%s' "$HQ_RTR_HOST";;
    BR-RTR) printf '%s' "$BR_RTR_HOST";;
    HQ-SRV) printf '%s' "$HQ_SRV_HOST";;
    BR-SRV) printf '%s' "$BR_SRV_HOST";;
    *) die "Неизвестный узел: $1";;
  esac
}
node_user() {
  case "$1" in
    ISP) printf '%s' "$ISP_USER";;
    HQ-RTR) printf '%s' "$HQ_RTR_USER";;
    BR-RTR) printf '%s' "$BR_RTR_USER";;
    HQ-SRV) printf '%s' "$HQ_SRV_USER";;
    BR-SRV) printf '%s' "$BR_SRV_USER";;
    *) die "Неизвестный узел: $1";;
  esac
}

SSH_BASE=(-i "$SSH_KEY_FILE" -p "$SSH_PORT" -o IdentitiesOnly=yes -o BatchMode=yes
  -o ConnectTimeout=8 -o ServerAliveInterval=15 -o ServerAliveCountMax=2
  -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$SSH_KNOWN_HOSTS"
  -o GlobalKnownHostsFile=/dev/null)
remote_run() {
  local node="$1"; shift
  local host user
  host="$(node_host "$node")"; user="$(node_user "$node")"
  ssh "${SSH_BASE[@]}" "$user@$host" "$@"
}
remote_root_script() {
  local node="$1" script="$2" host user
  host="$(node_host "$node")"; user="$(node_user "$node")"
  if [[ "$node" == "ISP" ]]; then
    ssh "${SSH_BASE[@]}" "$user@$host" "NODE=$node bash -s" < "$script"
  else
    ssh "${SSH_BASE[@]}" "$user@$host" "sudo -n env NODE=$node bash -s" < "$script"
  fi
}

remote_root_text() {
  local node="$1" text="$2" host user
  host="$(node_host "$node")"; user="$(node_user "$node")"
  if [[ "$node" == "ISP" ]]; then
    printf '%s\n' "$text" | ssh "${SSH_BASE[@]}" "$user@$host" 'bash -s'
  else
    printf '%s\n' "$text" | ssh "${SSH_BASE[@]}" "$user@$host" 'sudo -n bash -s'
  fi
}
