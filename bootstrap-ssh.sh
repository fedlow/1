#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$ROOT_DIR/lib/common.sh"
need_root

# Control plane is HQ-CLI. Use only TCP/2026; never fall back to TCP/22.
command -v ssh >/dev/null 2>&1 || die 'Не найден ssh-клиент.'
command -v ssh-keygen >/dev/null 2>&1 || die 'Не найден ssh-keygen (openssh-clients).'
command -v ssh-copy-id >/dev/null 2>&1 || die 'Не найден ssh-copy-id (openssh-clients).'

install -d -m 0700 /root/.ssh
touch "$SSH_KNOWN_HOSTS"
chmod 0600 "$SSH_KNOWN_HOSTS"

# Generate the controller key once. Existing keys are preserved.
if [[ ! -s "$SSH_KEY_FILE" ]]; then
  ssh-keygen -q -t ed25519 -N '' -f "$SSH_KEY_FILE" -C 'demo2026-hq-cli-controller'
elif [[ ! -s "${SSH_KEY_FILE}.pub" ]]; then
  ssh-keygen -y -f "$SSH_KEY_FILE" >"${SSH_KEY_FILE}.pub"
fi
[[ -s "$SSH_KEY_FILE" && -s "${SSH_KEY_FILE}.pub" ]] || die 'Не удалось создать пару SSH-ключей.'
chmod 0600 "$SSH_KEY_FILE"
chmod 0644 "${SSH_KEY_FILE}.pub"
printf 'Ключ HQ-CLI: %s\n' "$SSH_KEY_FILE"
printf 'Публичный ключ: %s.pub\n\n' "$SSH_KEY_FILE"

key_login_ok() {
  local user="$1" host="$2"
  ssh -i "$SSH_KEY_FILE" -p "$SSH_PORT" \
    -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=5 \
    -o StrictHostKeyChecking=accept-new \
    -o UserKnownHostsFile="$SSH_KNOWN_HOSTS" \
    -o GlobalKnownHostsFile=/dev/null \
    "$user@$host" 'true' >/dev/null 2>&1
}

port_ready() {
  local host="$1"
  timeout 3 bash -c ":</dev/tcp/$host/$SSH_PORT" >/dev/null 2>&1
}

nodes=(ISP HQ-RTR BR-RTR HQ-SRV BR-SRV)
ready=()
pending=()
for node in "${nodes[@]}"; do
  host="$(node_host "$node")"
  user="$(node_user "$node")"
  printf '\n===== %s (%s, %s, TCP/%s) =====\n' "$node" "$host" "$user" "$SSH_PORT"

  if ! port_ready "$host"; then
    echo 'Порт 2026 пока недоступен. Ключ не отправлялся; порт 22 не проверяется.'
    pending+=("$node ($host): SSH/2026 недоступен")
    continue
  fi

  if key_login_ok "$user" "$host"; then
    echo 'Ключ уже установлен — вход работает.'
  else
    echo 'Устанавливаю публичный ключ через существующий парольный SSH-доступ.'
    echo 'Введи пароль этой учётной записи, когда SSH его запросит.'
    if ! ssh-copy-id -i "${SSH_KEY_FILE}.pub" -p "$SSH_PORT" \
        -o IdentitiesOnly=yes \
        -o PubkeyAuthentication=no \
        -o PreferredAuthentications=password \
        -o NumberOfPasswordPrompts=1 \
        -o ConnectTimeout=8 \
        -o StrictHostKeyChecking=accept-new \
        -o UserKnownHostsFile="$SSH_KNOWN_HOSTS" \
        -o GlobalKnownHostsFile=/dev/null \
        "$user@$host"; then
      pending+=("$node ($host): не удалось установить ключ по паролю")
      continue
    fi
  fi

  if key_login_ok "$user" "$host"; then
    echo 'Проверка ключа: OK.'
    if [[ "$node" != ISP ]] && ! ssh -i "$SSH_KEY_FILE" -p "$SSH_PORT" \
        -o IdentitiesOnly=yes -o BatchMode=yes -o ConnectTimeout=5 \
        -o StrictHostKeyChecking=accept-new \
        -o UserKnownHostsFile="$SSH_KNOWN_HOSTS" \
        -o GlobalKnownHostsFile=/dev/null \
        "$user@$host" 'sudo -n true' >/dev/null 2>&1; then
      pending+=("$node ($host): ключ работает, но sudo без пароля не настроен")
    else
      ready+=("$node ($host)")
    fi
  else
    pending+=("$node ($host): ключ установлен, но вход по нему не прошёл")
  fi
done

printf '\n===== ИТОГ SSH/2026 =====\n'
if (( ${#ready[@]} )); then
  printf 'Готово:\n'
  printf '  - %s\n' "${ready[@]}"
fi
if (( ${#pending[@]} )); then
  printf '\nПока не готовы:\n'
  printf '  - %s\n' "${pending[@]}"
  printf '\nКлюч создан на HQ-CLI и сохранён в %s.\n' "$SSH_KEY_FILE"
  printf 'На доступных по паролю ВМ он устанавливается автоматически.\n'
  printf 'Для ВМ без SSH/2026 сначала нужен первоначальный доступ к этому порту.\n'
  exit 20
fi

printf '\nSSH/2026 и sudo (где требуется) проверены на всех пяти удалённых ВМ.\n'
