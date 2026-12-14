#!/usr/bin/env bash
set -Eeuo pipefail
[[ ${EUID:-$(id -u)} -eq 0 ]] || { echo 'Run as root from this VM console.' >&2; exit 1; }
NODE="${1:-}"
KEY="${2:-}"
[[ "$NODE" =~ ^(ISP|HQ-RTR|BR-RTR|HQ-SRV|BR-SRV|HQ-CLI)$ ]] || { echo 'NODE must be ISP/HQ-RTR/BR-RTR/HQ-SRV/BR-SRV/HQ-CLI' >&2; exit 2; }
[[ "$KEY" == ssh-ed25519\ * || "$KEY" == ssh-rsa\ * ]] || { echo 'Pass the complete HQ-CLI public key as argument 2.' >&2; exit 3; }

LAB_PASSWORD='P@ssw0rd'
case "$NODE" in
  ISP) USER=root; HOME_DIR=/root ;;
  HQ-RTR|BR-RTR)
    USER=net_admin
    id "$USER" >/dev/null 2>&1 || useradd -m -s /bin/bash "$USER"
    echo "$USER:$LAB_PASSWORD" | chpasswd
    usermod -aG wheel "$USER" 2>/dev/null || true
    install -d -m 0755 /etc/sudoers.d
    printf '%s ALL=(ALL) NOPASSWD: ALL\n' "$USER" >/etc/sudoers.d/demo2026-ssh
    chmod 0440 /etc/sudoers.d/demo2026-ssh
    visudo -cf /etc/sudoers.d/demo2026-ssh >/dev/null
    HOME_DIR="$(getent passwd "$USER" | cut -d: -f6)" ;;
  *)
    USER=sshuser
    if ! id "$USER" >/dev/null 2>&1; then
      if ! getent passwd 2026 >/dev/null 2>&1; then useradd -m -u 2026 -s /bin/bash "$USER"; else useradd -m -s /bin/bash "$USER"; fi
    fi
    echo "$USER:$LAB_PASSWORD" | chpasswd
    usermod -aG wheel "$USER" 2>/dev/null || true
    install -d -m 0755 /etc/sudoers.d
    printf '%s ALL=(ALL) NOPASSWD: ALL\n' "$USER" >/etc/sudoers.d/demo2026-ssh
    chmod 0440 /etc/sudoers.d/demo2026-ssh
    visudo -cf /etc/sudoers.d/demo2026-ssh >/dev/null
    HOME_DIR="$(getent passwd "$USER" | cut -d: -f6)" ;;
esac

command -v sshd >/dev/null 2>&1 || {
  if command -v dnf >/dev/null 2>&1; then
    pgrep -x dnf >/dev/null 2>&1 && { echo 'DNF is busy; install openssh-server after it finishes.' >&2; exit 4; }
    systemctl stop dnfdaemon.service >/dev/null 2>&1 || true
    dnf -y --disablerepo=r7-office install openssh-server
  else
    apt-get update -qq && apt-get install -y openssh-server
  fi
}
install -d -o "$USER" -g "$USER" -m 0700 "$HOME_DIR/.ssh"
touch "$HOME_DIR/.ssh/authorized_keys"
grep -qxF "$KEY" "$HOME_DIR/.ssh/authorized_keys" || printf '%s\n' "$KEY" >>"$HOME_DIR/.ssh/authorized_keys"
chown "$USER:$USER" "$HOME_DIR/.ssh/authorized_keys"
chmod 0600 "$HOME_DIR/.ssh/authorized_keys"

if command -v semanage >/dev/null 2>&1; then
  semanage port -a -t ssh_port_t -p tcp 2026 2>/dev/null || semanage port -m -t ssh_port_t -p tcp 2026 2>/dev/null || true
elif command -v getenforce >/dev/null 2>&1 && [[ "$(getenforce)" == Enforcing ]]; then
  echo 'SELinux is enforcing but semanage is unavailable. Install policycoreutils-python-utils, then rerun; SELinux will not be disabled.' >&2
  exit 5
fi

install -d -m 0755 /etc/ssh/sshd_config.d
CFG=/etc/ssh/sshd_config
[[ -f "$CFG" ]] || CFG=/etc/openssh/sshd_config
[[ -f "$CFG" ]] || { echo 'sshd_config not found.' >&2; exit 6; }
for f in "$CFG" /etc/ssh/sshd_config.d/*.conf; do
  [[ -f "$f" ]] || continue
  sed -ri 's/^[[:space:]]*(Port|AllowUsers|MaxAuthTries|Banner|PermitRootLogin|PasswordAuthentication|PubkeyAuthentication)[[:space:]]+/# disabled by demo2026: \1 /' "$f"
done
grep -qE '^[[:space:]]*Include[[:space:]].*sshd_config[.]d' "$CFG" || sed -i '1i Include /etc/ssh/sshd_config.d/*.conf' "$CFG"
if [[ "$NODE" == ISP ]]; then
  printf 'Port 2026\nPubkeyAuthentication yes\nPasswordAuthentication no\nPermitRootLogin prohibit-password\n' >/etc/ssh/sshd_config.d/00-demo2026.conf
elif [[ "$NODE" == HQ-SRV || "$NODE" == BR-SRV ]]; then
  printf 'Authorized access only\n' >/etc/ssh/authorized_only_banner
  printf 'Port 2026\nPubkeyAuthentication yes\nPasswordAuthentication yes\nPermitRootLogin no\nAllowUsers sshuser\nMaxAuthTries 2\nBanner /etc/ssh/authorized_only_banner\n' >/etc/ssh/sshd_config.d/00-demo2026.conf
else
  printf 'Port 2026\nPubkeyAuthentication yes\nPasswordAuthentication yes\nPermitRootLogin no\n' >/etc/ssh/sshd_config.d/00-demo2026.conf
fi
if systemctl is-active --quiet firewalld 2>/dev/null; then firewall-cmd --permanent --add-port=2026/tcp >/dev/null; firewall-cmd --reload >/dev/null; fi
sshd -t
systemctl enable --now sshd >/dev/null
systemctl restart sshd
ss -lnt | grep -qE '(^|[[:space:]])[^[:space:]]*:2026([[:space:]]|$)'
echo "$NODE ready: key-based SSH/2026; SELinux was not disabled."
