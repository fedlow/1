#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$ROOT_DIR/lib/common.sh"
need_root

# Control plane is Host-Only; use key-only TCP/2026. Never fall back to TCP/22.
command -v ssh >/dev/null 2>&1 || die 'Не найден ssh-клиент.'
command -v ssh-keygen >/dev/null 2>&1 || die 'Не найден ssh-keygen (openssh-clients).'
install -d -m 0700 /root/.ssh
if [[ ! -s "$SSH_KEY_FILE" ]]; then
  ssh-keygen -q -t ed25519 -N '' -f "$SSH_KEY_FILE" -C 'demo2026-hq-cli-controller'
fi
chmod 0600 "$SSH_KEY_FILE"
PUBKEY="$(cat "${SSH_KEY_FILE}.pub")"

# Prepare HQ-CLI itself so Ansible can reach it through the same management port.
bash "$ROOT_DIR/prepare/prepare-local-key.sh" HQ-CLI "$PUBKEY"

nodes=(ISP HQ-RTR BR-RTR HQ-SRV BR-SRV)
missing=()
for node in "${nodes[@]}"; do
  host="$(node_host "$node")"
  user="$(node_user "$node")"
  if ! ssh -i "$SSH_KEY_FILE" -p 2026 \
      -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=5 \
      -o StrictHostKeyChecking=accept-new \
      -o UserKnownHostsFile="$SSH_KNOWN_HOSTS" \
      -o GlobalKnownHostsFile=/dev/null \
      "$user@$host" 'true' >/dev/null 2>&1; then
    missing+=("$node ($host, пользователь $user)")
    continue
  fi
  if [[ "$node" != ISP ]] && ! ssh -i "$SSH_KEY_FILE" -p 2026 \
      -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=5 \
      -o StrictHostKeyChecking=accept-new \
      -o UserKnownHostsFile="$SSH_KNOWN_HOSTS" \
      -o GlobalKnownHostsFile=/dev/null \
      "$user@$host" 'sudo -n true' >/dev/null 2>&1; then
    missing+=("$node ($host): SSH работает, но нет sudo без пароля")
  fi
done

if (( ${#missing[@]} )); then
  printf '\nSSH/2026 не готов на следующих ВМ:\n' >&2
  printf '  - %s\n' "${missing[@]}" >&2
  printf '\nНа HQ-CLI скопируй публичный ключ:\n  cat %s.pub\n\n' "$SSH_KEY_FILE" >&2
  printf 'На консоли каждой проблемной ВМ под root скачай helper:\n' >&2
  printf '  curl -fsSL https://raw.githubusercontent.com/fedlow/1/main/prepare/prepare-local-key.sh -o /root/prepare-local-key.sh\n' >&2
  printf 'И выполни, подставив NODE и полный публичный ключ из HQ-CLI:\n' >&2
  printf "  bash /root/prepare-local-key.sh ИМЯ-ВМ 'ssh-ed25519 AAAA... demo2026-hq-cli-controller'\n\n" >&2
  printf 'Поддерживаемые имена: ISP, HQ-RTR, BR-RTR, HQ-SRV, BR-SRV.\n' >&2
  printf 'Затем повтори запуск. Порт 22 не используется.\n' >&2
  exit 20
fi

printf 'SSH/2026 подтверждён с HQ-CLI на всех пяти удалённых ВМ; HQ-CLI подготовлена локально.\n'
