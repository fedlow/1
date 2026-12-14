#!/usr/bin/env bash
set -Eeuo pipefail
ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$ROOT_DIR/config/inventory.env"
source "$ROOT_DIR/lib/common.sh"
need_root

if ! command -v sshpass >/dev/null 2>&1; then install_local_package sshpass; fi
mkdir -p /root/.ssh
chmod 700 /root/.ssh
if [[ ! -s "$SSH_KEY_FILE" ]]; then ssh-keygen -q -t ed25519 -N '' -f "$SSH_KEY_FILE" -C 'module1-module2-automation'; fi
chmod 600 "$SSH_KEY_FILE"
PUBKEY="$(cat "${SSH_KEY_FILE}.pub")"

# All management connections use the Host-Only network. In particular, ISP is
# 192.168.56.100 here; 172.16.1.1 is its WAN-facing exam address, not the
# controller-management address.
port_open() {
  local host="$1" port="$2"
  timeout 3 bash -c ":</dev/tcp/${host}/${port}" >/dev/null 2>&1
}
missing=()
while IFS='|' read -r node host oldport; do
  [[ -n "$node" ]] || continue
  if ! port_open "$host" 2026 && ! port_open "$host" "$oldport"; then
    missing+=("$node ($host): TCP/2026 и TCP/$oldport недоступны")
  fi
done <<EOF_PORTS
ISP|${ISP_HOST}|${ISP_BOOTSTRAP_PORT}
HQ-RTR|${HQ_RTR_HOST}|${HQ_RTR_BOOTSTRAP_PORT}
BR-RTR|${BR_RTR_HOST}|${BR_RTR_BOOTSTRAP_PORT}
HQ-SRV|${HQ_SRV_HOST}|${HQ_SRV_BOOTSTRAP_PORT}
BR-SRV|${BR_SRV_HOST}|${BR_SRV_BOOTSTRAP_PORT}
EOF_PORTS
if (( ${#missing[@]} )); then
  printf '\nНет начального SSH-доступа к следующим ВМ:\n' >&2
  printf '  - %s\n' "${missing[@]}" >&2
  printf '\nЭто нельзя исправить удалённо: на консоли каждой указанной ВМ один раз выполни:\n' >&2
  printf '  curl -fsSL https://raw.githubusercontent.com/fedlow/1/main/prepare/prepare-local.sh -o /root/prepare-local.sh\n' >&2
  printf '  bash /root/prepare-local.sh ИМЯ-ВМ\n' >&2
  printf '\nЗатем снова запусти bootstrap-ssh.sh на HQ-CLI. Скрипт не будет\n' >&2
  printf 'пытаться подключаться к WAN-адресу ISP и не начнёт менять модули.\n' >&2
  exit 20
fi

remote_bootstrap() {
  local node="$1" host="$2" user="$3" pass="$4" oldport="$5" sudo_mode="$6"
  local connect_port="$oldport"
  local ssh_opts=(-o ConnectTimeout=6 -o StrictHostKeyChecking=accept-new
    -o UserKnownHostsFile="$SSH_KNOWN_HOSTS" -o GlobalKnownHostsFile=/dev/null
    -o PubkeyAuthentication=no -o PreferredAuthentications=password,keyboard-interactive)
  export SSHPASS="$pass"
  # Prefer 2026 whenever it is already active. Port 22 is used only for the one-time bootstrap
  # on ISP and routers that still listen on the legacy management port.
  if [[ "$oldport" == "2026" ]]; then
    sshpass -e ssh "${ssh_opts[@]}" -p 2026 "$user@$host" 'true' >/dev/null 2>&1 \
      || die "$node: парольный вход на порту 2026 не прошёл.";
    connect_port=2026
  elif sshpass -e ssh "${ssh_opts[@]}" -p 2026 "$user@$host" 'true' >/dev/null 2>&1; then
    connect_port=2026
  else
    sshpass -e ssh "${ssh_opts[@]}" -p "$oldport" "$user@$host" 'true' >/dev/null 2>&1 \
      || die "$node: недоступен исходный SSH-порт $oldport для первичного включения 2026.";
    connect_port="$oldport"
  fi

  # Install the HQ-CLI public key for the account used by automation.
  printf '%s\n' "$PUBKEY" | sshpass -e ssh "${ssh_opts[@]}" -p "$connect_port" "$user@$host" \
    'read -r k; umask 077; mkdir -p ~/.ssh; touch ~/.ssh/authorized_keys; grep -qxF "$k" ~/.ssh/authorized_keys || printf "%s\n" "$k" >> ~/.ssh/authorized_keys; chmod 700 ~/.ssh; chmod 600 ~/.ssh/authorized_keys' >/dev/null

  local admin_script='set -e
install -d -m 0755 /etc/ssh/sshd_config.d
for f in /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf; do
  [ -f "$f" ] || continue
  sed -ri "s/^[[:space:]]*Port[[:space:]]+/# disabled by module automation: &/" "$f"
done
if ! grep -qE "^[[:space:]]*Include[[:space:]].*sshd_config[.]d" /etc/ssh/sshd_config; then sed -i "1i Include /etc/ssh/sshd_config.d/*.conf" /etc/ssh/sshd_config; fi
printf "Port 2026\n" > /etc/ssh/sshd_config.d/00-module-automation-port.conf
if ! command -v semanage >/dev/null 2>&1; then
  if command -v dnf >/dev/null 2>&1; then dnf -y install policycoreutils-python-utils >/dev/null 2>&1 || true; fi
fi
if command -v semanage >/dev/null 2>&1; then semanage port -a -t ssh_port_t -p tcp 2026 2>/dev/null || semanage port -m -t ssh_port_t -p tcp 2026 2>/dev/null || true; fi
if ! command -v semanage >/dev/null 2>&1 && command -v setenforce >/dev/null 2>&1; then setenforce 0 2>/dev/null || true; fi
if systemctl is-active --quiet firewalld 2>/dev/null; then firewall-cmd --permanent --add-port=2026/tcp >/dev/null; firewall-cmd --reload >/dev/null; fi
sshd -t
systemctl enable --now sshd >/dev/null
systemctl restart sshd'
  if [[ "$sudo_mode" == "yes" ]]; then
    sshpass -e ssh "${ssh_opts[@]}" -p "$connect_port" "$user@$host" "sudo -n bash -c '$admin_script'" >/dev/null 2>&1 \
      || die "$node: не удалось настроить sshd через sudo без пароля.";
  else
    sshpass -e ssh "${ssh_opts[@]}" -p "$connect_port" "$user@$host" "bash -c '$admin_script'" >/dev/null 2>&1 \
      || die "$node: не удалось настроить sshd.";
  fi

  unset SSHPASS
  ssh -i "$SSH_KEY_FILE" -p 2026 -o IdentitiesOnly=yes -o BatchMode=yes \
    -o ConnectTimeout=8 -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$SSH_KNOWN_HOSTS" \
    -o GlobalKnownHostsFile=/dev/null "$user@$host" 'true' >/dev/null \
    || die "$node: ключевой вход по SSH/2026 не подтвердился.";
  log "$node: SSH/2026 готов"
}

# ISP uses its routed address; its Host-Only address did not accept SSH in the saved logs.
remote_bootstrap ISP "$ISP_HOST" root "$ROOT_PASSWORD" "$ISP_BOOTSTRAP_PORT" no
remote_bootstrap HQ-RTR "$HQ_RTR_HOST" net_admin "$LAB_PASSWORD" "$HQ_RTR_BOOTSTRAP_PORT" yes
remote_bootstrap BR-RTR "$BR_RTR_HOST" net_admin "$LAB_PASSWORD" "$BR_RTR_BOOTSTRAP_PORT" yes
remote_bootstrap HQ-SRV "$HQ_SRV_HOST" sshuser "$LAB_PASSWORD" "$HQ_SRV_BOOTSTRAP_PORT" yes
remote_bootstrap BR-SRV "$BR_SRV_HOST" sshuser "$LAB_PASSWORD" "$BR_SRV_BOOTSTRAP_PORT" yes

# HQ-CLI is the control machine; configure its own SSH listener for the Ansible inventory.
if ! command -v sshd >/dev/null 2>&1; then
  if command -v dnf >/dev/null 2>&1; then dnf -y install openssh-server; else apt-get update -qq && apt-get install -y openssh-server; fi
fi
if ! id sshuser >/dev/null 2>&1; then useradd -m -s /bin/bash sshuser; fi
echo "sshuser:$LAB_PASSWORD" | chpasswd
usermod -aG wheel sshuser 2>/dev/null || true
install -d -m 0755 /etc/sudoers.d
printf 'sshuser ALL=(ALL) NOPASSWD: ALL\n' > /etc/sudoers.d/sshuser-automation
chmod 0440 /etc/sudoers.d/sshuser-automation
visudo -cf /etc/sudoers.d/sshuser-automation >/dev/null
install -d -o sshuser -g sshuser -m 0700 /home/sshuser/.ssh
touch /home/sshuser/.ssh/authorized_keys
grep -qxF "$PUBKEY" /home/sshuser/.ssh/authorized_keys || printf '%s\n' "$PUBKEY" >> /home/sshuser/.ssh/authorized_keys
chown sshuser:sshuser /home/sshuser/.ssh/authorized_keys
chmod 0600 /home/sshuser/.ssh/authorized_keys
install -d -m 0755 /etc/ssh/sshd_config.d
for f in /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf; do
  [[ -f "$f" ]] || continue
  sed -ri 's/^[[:space:]]*Port[[:space:]]+/# disabled by module automation: &/' "$f"
done
if ! grep -qE '^[[:space:]]*Include[[:space:]].*sshd_config[.]d' /etc/ssh/sshd_config; then sed -i '1i Include /etc/ssh/sshd_config.d/*.conf' /etc/ssh/sshd_config; fi
printf 'Port 2026\n' > /etc/ssh/sshd_config.d/00-module-automation-port.conf
if ! command -v semanage >/dev/null 2>&1; then dnf -y install policycoreutils-python-utils >/dev/null 2>&1 || true; fi
if command -v semanage >/dev/null 2>&1; then semanage port -a -t ssh_port_t -p tcp 2026 2>/dev/null || semanage port -m -t ssh_port_t -p tcp 2026 2>/dev/null || true; fi
if systemctl is-active --quiet firewalld 2>/dev/null; then firewall-cmd --permanent --add-port=2026/tcp >/dev/null; firewall-cmd --reload >/dev/null; fi
sshd -t
systemctl enable --now sshd >/dev/null
systemctl restart sshd
log "HQ-CLI: SSH/2026 готов"
