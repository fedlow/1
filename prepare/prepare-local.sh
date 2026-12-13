#!/usr/bin/env bash
set -Eeuo pipefail

# Run from the local console of one VM only when SSH bootstrap from HQ-CLI is unavailable.
[[ ${EUID:-$(id -u)} -eq 0 ]] || { echo 'Запусти от root.' >&2; exit 1; }
NODE="${1:-}"
[[ -n "$NODE" ]] || { echo 'Укажи ВМ: ISP | HQ-RTR | BR-RTR | HQ-SRV | BR-SRV | HQ-CLI' >&2; exit 2; }
LAB_PASSWORD='P@ssw0rd'
ROOT_PASSWORD='toor'

pkg() {
  if command -v dnf >/dev/null 2>&1; then dnf -y install "$@"
  elif command -v apt-get >/dev/null 2>&1; then apt-get update -qq && apt-get install -y "$@"
  else echo 'Не найден пакетный менеджер.' >&2; exit 3; fi
}
ensure_user() {
  local user="$1" uid="${2:-}" password="$3"
  if ! id "$user" >/dev/null 2>&1; then
    if [[ -n "$uid" ]] && ! getent passwd "$uid" >/dev/null; then
      useradd -m -u "$uid" -s /bin/bash "$user"
    else
      useradd -m -s /bin/bash "$user"
    fi
  fi
  echo "$user:$password" | chpasswd
}

command -v sshd >/dev/null 2>&1 || pkg openssh-server
case "$NODE" in
  ISP)
    echo "root:$ROOT_PASSWORD" | chpasswd
    ;;
  HQ-RTR|BR-RTR)
    ensure_user net_admin '' "$LAB_PASSWORD"
    usermod -aG wheel net_admin 2>/dev/null || true
    install -d -m 0755 /etc/sudoers.d
    printf 'net_admin ALL=(ALL) NOPASSWD: ALL\n' > /etc/sudoers.d/net_admin-automation
    chmod 0440 /etc/sudoers.d/net_admin-automation
    visudo -cf /etc/sudoers.d/net_admin-automation >/dev/null
    ;;
  HQ-SRV|BR-SRV|HQ-CLI)
    ensure_user sshuser 2026 "$LAB_PASSWORD"
    usermod -aG wheel sshuser 2>/dev/null || true
    install -d -m 0755 /etc/sudoers.d
    printf 'sshuser ALL=(ALL) NOPASSWD: ALL\n' > /etc/sudoers.d/sshuser-automation
    chmod 0440 /etc/sudoers.d/sshuser-automation
    visudo -cf /etc/sudoers.d/sshuser-automation >/dev/null
    ;;
  *) echo "Неизвестная ВМ: $NODE" >&2; exit 4;;
esac

install -d -m 0755 /etc/ssh/sshd_config.d
for f in /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf; do
  [[ -f "$f" ]] || continue
  sed -ri 's/^[[:space:]]*Port[[:space:]]+/# disabled by local preparation: &/' "$f"
done
if ! grep -qE '^[[:space:]]*Include[[:space:]].*sshd_config[.]d' /etc/ssh/sshd_config; then
  sed -i '1i Include /etc/ssh/sshd_config.d/*.conf' /etc/ssh/sshd_config
fi
printf 'Port 2026\n' > /etc/ssh/sshd_config.d/00-module-automation-port.conf
if ! command -v semanage >/dev/null 2>&1 && command -v dnf >/dev/null 2>&1; then
  dnf -y install policycoreutils-python-utils >/dev/null 2>&1 || true
fi
if command -v semanage >/dev/null 2>&1; then
  semanage port -a -t ssh_port_t -p tcp 2026 2>/dev/null || semanage port -m -t ssh_port_t -p tcp 2026 2>/dev/null || true
fi
if systemctl is-active --quiet firewalld 2>/dev/null; then
  firewall-cmd --permanent --add-port=2026/tcp >/dev/null
  firewall-cmd --reload >/dev/null
fi

if [[ "$NODE" == HQ-SRV || "$NODE" == BR-SRV ]]; then
  printf '%s\n' 'Authorized access only' > /etc/ssh/authorized_only_banner
  chmod 0644 /etc/ssh/authorized_only_banner
  for f in /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf; do
    [[ -f "$f" ]] || continue
    sed -ri 's/^[[:space:]]*(Port|AllowUsers|MaxAuthTries|Banner|PermitRootLogin|PasswordAuthentication)[[:space:]]+/# disabled by local preparation: \1 /' "$f"
  done
  if ! grep -qE '^[[:space:]]*Include[[:space:]].*sshd_config[.]d' /etc/ssh/sshd_config; then
    sed -i '1i Include /etc/ssh/sshd_config.d/*.conf' /etc/ssh/sshd_config
  fi
  cat > /etc/ssh/sshd_config.d/00-module-exam.conf <<'SSHCONF'
Port 2026
AllowUsers sshuser
MaxAuthTries 2
Banner /etc/ssh/authorized_only_banner
PermitRootLogin no
PasswordAuthentication yes
SSHCONF
  if command -v setenforce >/dev/null 2>&1; then setenforce 0 2>/dev/null || true; fi
  if [[ -f /etc/selinux/config ]]; then sed -ri 's/^SELINUX=.*/SELINUX=permissive/' /etc/selinux/config; fi
fi

sshd -t
systemctl enable --now sshd >/dev/null
systemctl restart sshd
ss -lnt | grep -qE '(^|[[:space:]])[^[:space:]]*:2026([[:space:]]|$)'
echo "$NODE подготовлена: SSH/2026 включён."
