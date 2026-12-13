#!/usr/bin/env bash
set -Eeuo pipefail
LAB_PASSWORD='P@ssw0rd'
install_pkg() { if command -v dnf >/dev/null 2>&1; then dnf -y install "$@"; else apt-get update -qq && apt-get install -y "$@"; fi; }

if ! command -v chronyd >/dev/null 2>&1; then install_pkg chrony; fi
conf=/etc/chrony.conf
[[ -f "$conf" ]] || touch "$conf"
tmp="${conf}.exam.tmp"
awk '
  $1 == "pool" {
    if ($2 == "pool.ntp.org" && !pool_found) {
      print "pool pool.ntp.org iburst prefer minstratum 4"
      pool_found=1
    } else if ($2 == "pool.ntp.org") {
      next
    } else {
      print "# disabled default NTP source: " $0
    }
    next
  }
  $1 == "server" {
    print "# disabled default NTP source: " $0
    next
  }
  $1 == "local" && $2 == "stratum" {
    if (!local_found) print "local stratum 5"
    local_found=1
    next
  }
  { print }
  END {
    if (!pool_found) print "pool pool.ntp.org iburst prefer minstratum 4"
    if (!local_found) print "local stratum 5"
  }
' "$conf" > "$tmp"
cat "$tmp" > "$conf"
rm -f "$tmp"
grep -qE '^[[:space:]]*allow[[:space:]]+172\.16\.0\.0/12' "$conf" || printf 'allow 172.16.0.0/12\n' >> "$conf"
grep -qE '^[[:space:]]*allow[[:space:]]+192\.168\.0\.0/16' "$conf" || printf 'allow 192.168.0.0/16\n' >> "$conf"
systemctl enable --now chronyd >/dev/null
systemctl restart chronyd

if ! command -v nginx >/dev/null 2>&1; then install_pkg nginx; fi
if ! command -v htpasswd >/dev/null 2>&1; then install_pkg httpd-tools; fi
install -d -m 0755 /etc/nginx/conf.d
if [[ ! -f /etc/nginx/.htpasswd ]] || ! grep -q '^WEB:' /etc/nginx/.htpasswd; then
  htpasswd -Bbn WEB "$LAB_PASSWORD" > /etc/nginx/.htpasswd
fi
chown root:nginx /etc/nginx/.htpasswd 2>/dev/null || chown root:root /etc/nginx/.htpasswd
chmod 0640 /etc/nginx/.htpasswd

# Preserve already configured virtual hosts; create either missing block only.
if ! grep -Rqs 'server_name[[:space:]].*web\.au-team\.irpo' /etc/nginx/conf.d; then
cat >> /etc/nginx/conf.d/module2-proxy.conf <<'NGINX'
server {
    listen 80;
    server_name web.au-team.irpo;
    auth_basic "Restricted";
    auth_basic_user_file /etc/nginx/.htpasswd;
    location / {
        proxy_pass http://172.16.1.2:8080;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
NGINX
fi
if ! grep -Rqs 'server_name[[:space:]].*docker\.au-team\.irpo' /etc/nginx/conf.d; then
cat >> /etc/nginx/conf.d/module2-proxy.conf <<'NGINX'
server {
    listen 80;
    server_name docker.au-team.irpo;
    location / {
        proxy_pass http://172.16.2.2:8080;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;
    }
}
NGINX
fi
WEB_FILE="$(grep -Rl 'server_name[[:space:]].*web\.au-team\.irpo' /etc/nginx/conf.d | head -n1 || true)"
if [[ -n "$WEB_FILE" ]] && ! grep -q 'auth_basic' "$WEB_FILE"; then
  sed -i '/server_name[[:space:]].*web\.au-team\.irpo/a\    auth_basic "Restricted";\n    auth_basic_user_file /etc/nginx/.htpasswd;' "$WEB_FILE"
fi
nginx -t
systemctl enable --now nginx >/dev/null
systemctl reload nginx
if systemctl is-active --quiet firewalld 2>/dev/null; then
  firewall-cmd --permanent --add-service=http >/dev/null
  firewall-cmd --permanent --add-service=ntp >/dev/null
  firewall-cmd --reload >/dev/null
fi
