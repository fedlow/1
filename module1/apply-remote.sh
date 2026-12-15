#!/usr/bin/env bash
set -Eeuo pipefail
NODE="${NODE:?NODE is required}"
DOMAIN="au-team.irpo"
TZ_LAB="Europe/Samara"
LAB_PASSWORD='P@ssw0rd'
OSPF_PASSWORD='P@ssw0rd'

pkg() {
  if command -v dnf >/dev/null 2>&1; then
  if pgrep -x dnf >/dev/null 2>&1; then
    echo "Уже запущен другой dnf (PID: $(pgrep -x dnf | paste -sd, -)); не запускаю вторую установку." >&2
    exit 90
  fi
  systemctl stop dnfdaemon.service >/dev/null 2>&1 || true
  dnf -y --disablerepo=r7-office install "$@"
  elif command -v apt-get >/dev/null 2>&1; then apt-get update -qq && apt-get install -y "$@"
  else echo "No supported package manager" >&2; exit 1; fi
}
profile_for_device() {
  local dev="$1" name pdev
  while IFS= read -r name; do
    pdev="$(nmcli -g connection.interface-name connection show "$name" 2>/dev/null || true)"
    [[ "$pdev" == "$dev" ]] && { printf '%s' "$name"; return 0; }
  done < <(nmcli -g NAME connection show 2>/dev/null)
  return 1
}
ensure_eth() {
  local dev="$1" method="$2" addr="${3:-}" gw="${4:-}" prof
  prof="$(profile_for_device "$dev" || true)"
  if [[ -z "$prof" ]]; then
    prof="exam-${dev}"
    if [[ "$method" == "auto" ]]; then
      nmcli connection add type ethernet con-name "$prof" ifname "$dev" ipv4.method auto ipv6.method disabled >/dev/null
    elif [[ "$method" == "disabled" ]]; then
      nmcli connection add type ethernet con-name "$prof" ifname "$dev" ipv4.method disabled ipv6.method disabled >/dev/null
    else
      if [[ -n "$gw" ]]; then
        nmcli connection add type ethernet con-name "$prof" ifname "$dev" ipv4.method manual ipv4.addresses "$addr" ipv4.gateway "$gw" ipv4.never-default no ipv6.method disabled >/dev/null
      else
        nmcli connection add type ethernet con-name "$prof" ifname "$dev" ipv4.method manual ipv4.addresses "$addr" ipv4.never-default yes ipv6.method disabled >/dev/null
      fi
    fi
    nmcli connection up "$prof" >/dev/null || true
  else
    if [[ "$method" == "auto" ]]; then
      [[ "$(nmcli -g ipv4.method connection show "$prof")" == "auto" ]] || nmcli connection modify "$prof" ipv4.method auto ipv4.addresses "" ipv4.gateway ""
    elif [[ "$method" == "disabled" ]]; then
      nmcli connection modify "$prof" ipv4.method disabled
    elif ! nmcli -g ipv4.addresses connection show "$prof" | grep -qF "$addr"; then
      if [[ -n "$gw" ]]; then nmcli connection modify "$prof" ipv4.method manual ipv4.addresses "$addr" ipv4.gateway "$gw" ipv4.never-default no
      else nmcli connection modify "$prof" ipv4.method manual ipv4.addresses "$addr" ipv4.gateway "" ipv4.never-default yes; fi
      nmcli connection up "$prof" >/dev/null || true
    fi
    if ! nmcli -g NAME connection show --active | grep -Fxq "$prof"; then nmcli connection up "$prof" >/dev/null || true; fi
  fi
}
ensure_vlan() {
  local con="$1" parent="$2" id="$3" ipmethod="$4" addr="${5:-}" gw="${6:-}" prof
  prof="$(profile_for_device "$parent.$id" || true)"
  if [[ -z "$prof" ]]; then
    prof="exam-vlan${id}"
    if [[ "$ipmethod" == "auto" ]]; then
      nmcli connection add type vlan con-name "$prof" ifname "$parent.$id" dev "$parent" id "$id" ipv4.method auto ipv6.method disabled >/dev/null
    else
      if [[ -n "$gw" ]]; then
        nmcli connection add type vlan con-name "$prof" ifname "$parent.$id" dev "$parent" id "$id" ipv4.method manual ipv4.addresses "$addr" ipv4.gateway "$gw" ipv6.method disabled >/dev/null
      else
        nmcli connection add type vlan con-name "$prof" ifname "$parent.$id" dev "$parent" id "$id" ipv4.method manual ipv4.addresses "$addr" ipv4.never-default yes ipv6.method disabled >/dev/null
      fi
    fi
    nmcli connection up "$prof" >/dev/null || true
  else
    if [[ "$ipmethod" == "auto" ]]; then
      [[ "$(nmcli -g ipv4.method connection show "$prof")" == "auto" ]] || nmcli connection modify "$prof" ipv4.method auto ipv4.addresses "" ipv4.gateway ""
    elif ! nmcli -g ipv4.addresses connection show "$prof" | grep -qF "$addr"; then
      if [[ -n "$gw" ]]; then nmcli connection modify "$prof" ipv4.method manual ipv4.addresses "$addr" ipv4.gateway "$gw" ipv6.method disabled
      else nmcli connection modify "$prof" ipv4.method manual ipv4.addresses "$addr" ipv4.gateway "" ipv4.never-default yes ipv6.method disabled; fi
      nmcli connection up "$prof" >/dev/null || true
    fi
    if ! nmcli -g NAME connection show --active | grep -Fxq "$prof"; then nmcli connection up "$prof" >/dev/null || true; fi
  fi
}

ensure_isp_route() {
  local profile="$1" dev="$2" network="$3" via="$4" current
  [[ -n "$profile" ]] || { echo "Не найден профиль NetworkManager для $dev" >&2; return 1; }
  current="$(nmcli -g ipv4.routes connection show "$profile" 2>/dev/null || true)"
  if ! grep -Fq "$network $via" <<<"$current"; then
    nmcli connection modify "$profile" +ipv4.routes "$network $via"
  fi
  ip -4 route replace "$network" via "$via" dev "$dev"
}
ensure_isp_routes() {
  local hq_profile br_profile
  hq_profile="$(profile_for_device enp0s8 || true)"
  br_profile="$(profile_for_device enp0s9 || true)"
  ensure_isp_route "$hq_profile" enp0s8 192.168.1.0/27 172.16.1.2
  ensure_isp_route "$hq_profile" enp0s8 192.168.2.0/28 172.16.1.2
  ensure_isp_route "$hq_profile" enp0s8 192.168.3.0/29 172.16.1.2
  ensure_isp_route "$br_profile" enp0s9 192.168.4.0/28 172.16.2.2
  echo "ISP: четыре внутренних маршрута сохранены в NetworkManager."
}

set_hostname_and_hosts() {
  hostnamectl set-hostname "$1.$DOMAIN"
  grep -vE '(^|[[:space:]])(isp|hq-rtr|br-rtr|hq-srv|hq-cli|br-srv)\.au-team\.irpo([[:space:]]|$)' /etc/hosts > /etc/hosts.exam.tmp || true
  cat >> /etc/hosts.exam.tmp <<'HOSTS'
172.16.1.1 isp.au-team.irpo isp
172.16.1.2 hq-rtr.au-team.irpo
172.16.2.2 br-rtr.au-team.irpo
192.168.1.2 hq-srv.au-team.irpo hq-srv
192.168.2.2 hq-cli.au-team.irpo hq-cli
192.168.4.2 br-srv.au-team.irpo br-srv
HOSTS
  cat /etc/hosts.exam.tmp > /etc/hosts
  rm -f /etc/hosts.exam.tmp
  timedatectl set-timezone "$TZ_LAB"
}
ensure_user() {
  local name="$1" uid="${2:-}" groups="${3:-wheel}"
  if ! id "$name" >/dev/null 2>&1; then
    if [[ -n "$uid" ]] && ! getent passwd "$uid" >/dev/null; then useradd -m -u "$uid" -s /bin/bash "$name"; else useradd -m -s /bin/bash "$name"; fi
  fi
  echo "$name:$LAB_PASSWORD" | chpasswd
  usermod -aG "$groups" "$name" 2>/dev/null || true
  install -d -m 0755 /etc/sudoers.d
  printf '%s ALL=(ALL) NOPASSWD: ALL\n' "$name" > "/etc/sudoers.d/90-${name}-lab"
  chmod 0440 "/etc/sudoers.d/90-${name}-lab"
}
ensure_forwarding() {
  cat > /etc/sysctl.d/99-exam-forwarding.conf <<'SYSCTL'
net.ipv4.ip_forward = 1
SYSCTL
  sysctl --system >/dev/null
}
write_nft() {
  local table="$1" contents="$2" f
  f="/etc/nftables/${table}.nft"
  command -v nft >/dev/null 2>&1 || pkg nftables
  install -d /etc/nftables /etc/sysconfig
  # Convert compact nft snippets to native syntax with line breaks before closing braces.
  printf '%s\n' "$contents" | sed -E \
    -e 's/[[:space:]]*\{[[:space:]]*/ {\n  /g' \
    -e 's/[[:space:]]*\}[[:space:]]*/\n}\n/g' \
    -e 's/;[[:space:]]*/;\n  /g' > "$f"
  nft -c -f "$f"
  local conf=/etc/sysconfig/nftables.conf
  touch "$conf"
  if ! grep -Fq 'include "/etc/nftables/*.nft"' "$conf" && ! grep -Fq "include \"$f\"" "$conf"; then
    printf '\ninclude "%s"\n' "$f" >> "$conf"
  fi
  systemctl enable nftables >/dev/null
  if systemctl is-active --quiet nftables; then
    nft list table inet "$table" >/dev/null 2>&1 && nft delete table inet "$table" || true
    nft -f "$f"
  else
    systemctl start nftables >/dev/null
    nft list table inet "$table" >/dev/null 2>&1 || nft -f "$f"
  fi
}

case "$NODE" in
  ISP)
    set_hostname_and_hosts isp
    ensure_eth enp0s3 auto
    ensure_eth enp0s8 manual 172.16.1.1/28
    ensure_eth enp0s9 manual 172.16.2.1/28
    ensure_isp_routes
    ensure_forwarding
    write_nft exam_nat_isp 'table inet exam_nat_isp { chain postrouting { type nat hook postrouting priority srcnat; oifname "enp0s3" masquerade; } }'
    ;;
  HQ-RTR)
    set_hostname_and_hosts hq-rtr
    ensure_eth enp0s3 manual 172.16.1.2/28 172.16.1.1
    ensure_eth enp0s8 disabled
    ensure_vlan vlan100 enp0s8 100 manual 192.168.1.1/27
    ensure_vlan vlan200 enp0s8 200 manual 192.168.2.1/28
    ensure_vlan vlan999 enp0s8 999 manual 192.168.3.1/29
    ensure_forwarding
    ensure_user net_admin "" wheel
    write_nft exam_nat_hq 'table inet exam_nat_hq { chain prerouting { type nat hook prerouting priority dstnat; ip daddr 172.16.1.2 tcp dport 8080 dnat to 192.168.1.2:80; ip daddr 172.16.1.2 tcp dport 2026 dnat to 192.168.1.2:2026; } chain postrouting { type nat hook postrouting priority srcnat; oifname "enp0s3" masquerade; } }'
    if ! profile_for_device tun1 >/dev/null 2>&1; then
      nmcli connection add type ip-tunnel con-name tun1 ifname tun1 ip-tunnel.mode gre ip-tunnel.local 172.16.1.2 ip-tunnel.remote 172.16.2.2 ip-tunnel.ttl 64 ipv4.method manual ipv4.addresses 10.10.10.1/30 ipv6.method disabled >/dev/null
      nmcli connection up tun1 >/dev/null || true
    fi
    if [[ ! -f /etc/frr/frr.conf ]] || ! grep -q '^router ospf' /etc/frr/frr.conf; then
      pkg frr
      sed -i 's/^ospfd=.*/ospfd=yes/' /etc/frr/daemons 2>/dev/null || true
      cat > /etc/frr/frr.conf <<FRR
frr version 8
frr defaults traditional
hostname hq-rtr
service integrated-vtysh-config
!
interface tun1
 ip ospf authentication
 ip ospf authentication-key $OSPF_PASSWORD
!
router ospf
 ospf router-id 10.10.10.1
 passive-interface default
 no passive-interface tun1
 network 192.168.1.0/27 area 0
 network 192.168.2.0/28 area 0
 network 192.168.3.0/29 area 0
 network 10.10.10.0/30 area 0
!
line vty
!
FRR
    fi
    systemctl enable --now frr >/dev/null || true
    systemctl restart frr >/dev/null || true
    # DHCP for VLAN 200, with gateway, DNS and search domain expected by HQ-CLI.
    if ! command -v dhcpd >/dev/null 2>&1; then pkg dhcp-server; fi
    cat > /etc/dhcp/dhcpd.conf <<'DHCP'
option domain-name "au-team.irpo";
option domain-name-servers 192.168.1.2;
default-lease-time 600;
max-lease-time 7200;
authoritative;
subnet 192.168.2.0 netmask 255.255.255.240 {
  range 192.168.2.2 192.168.2.14;
  option routers 192.168.2.1;
  option subnet-mask 255.255.255.240;
  option domain-name "au-team.irpo";
  option domain-name-servers 192.168.1.2;
}
DHCP
    printf 'DHCPDARGS=enp0s8.200\n' > /etc/sysconfig/dhcpd
    dhcpd -t
    systemctl enable --now dhcpd >/dev/null
    systemctl restart dhcpd >/dev/null
    ;;
  BR-RTR)
    set_hostname_and_hosts br-rtr
    ensure_eth enp0s3 manual 172.16.2.2/28 172.16.2.1
    ensure_eth enp0s8 manual 192.168.4.1/28
    ensure_forwarding
    ensure_user net_admin "" wheel
    write_nft exam_nat_br 'table inet exam_nat_br { chain prerouting { type nat hook prerouting priority dstnat; ip daddr 172.16.2.2 tcp dport 8080 dnat to 192.168.4.2:8080; ip daddr 172.16.2.2 tcp dport 2026 dnat to 192.168.4.2:2026; } chain postrouting { type nat hook postrouting priority srcnat; oifname "enp0s3" masquerade; } }'
    if ! profile_for_device tun1 >/dev/null 2>&1; then
      nmcli connection add type ip-tunnel con-name tun1 ifname tun1 ip-tunnel.mode gre ip-tunnel.local 172.16.2.2 ip-tunnel.remote 172.16.1.2 ip-tunnel.ttl 64 ipv4.method manual ipv4.addresses 10.10.10.2/30 ipv6.method disabled >/dev/null
      nmcli connection up tun1 >/dev/null || true
    fi
    if [[ ! -f /etc/frr/frr.conf ]] || ! grep -q '^router ospf' /etc/frr/frr.conf; then
      pkg frr
      sed -i 's/^ospfd=.*/ospfd=yes/' /etc/frr/daemons 2>/dev/null || true
      cat > /etc/frr/frr.conf <<FRR
frr version 8
frr defaults traditional
hostname br-rtr
service integrated-vtysh-config
!
interface tun1
 ip ospf authentication
 ip ospf authentication-key $OSPF_PASSWORD
!
router ospf
 ospf router-id 10.10.10.2
 passive-interface default
 no passive-interface tun1
 network 192.168.4.0/28 area 0
 network 10.10.10.0/30 area 0
!
line vty
!
FRR
    fi
    systemctl enable --now frr >/dev/null || true
    systemctl restart frr >/dev/null || true
    ;;
  HQ-SRV)
    set_hostname_and_hosts hq-srv
    ensure_eth enp0s3 disabled
    ensure_vlan vlan100 enp0s3 100 manual 192.168.1.2/27 192.168.1.1
    hq_vlan_profile="$(profile_for_device enp0s3.100)"
    nmcli connection modify "$hq_vlan_profile" ipv4.ignore-auto-dns yes ipv4.dns 192.168.1.2 ipv4.dns-search "$DOMAIN"
    nmcli connection up "$hq_vlan_profile" >/dev/null || true
    ensure_user sshuser 2026 wheel
    # BIND authoritative forward and reverse zones.
    if ! command -v named >/dev/null 2>&1; then pkg bind bind-utils; fi
    install -d -o root -g named -m 0770 /var/named
    cat > /var/named/au-team.irpo.zone <<'ZONE'
$TTL 3600
@ IN SOA hq-srv.au-team.irpo. hostmaster.au-team.irpo. ( 2026121301 3600 900 604800 3600 )
  IN NS hq-srv.au-team.irpo.
@ IN A 192.168.1.2
hq-rtr IN A 192.168.1.1
hq-rtr IN A 192.168.2.1
hq-rtr IN A 192.168.3.1
br-rtr IN A 192.168.4.1
hq-srv IN A 192.168.1.2
hq-cli IN A 192.168.2.2
br-srv IN A 192.168.4.2
web IN A 172.16.1.1
docker IN A 172.16.2.1
ZONE
    cat > /var/named/1.168.192.rev <<'ZONE'
$TTL 3600
@ IN SOA hq-srv.au-team.irpo. hostmaster.au-team.irpo. ( 2026121301 3600 900 604800 3600 )
  IN NS hq-srv.au-team.irpo.
1 IN PTR hq-rtr.au-team.irpo.
2 IN PTR hq-srv.au-team.irpo.
ZONE
    cat > /var/named/2.168.192.rev <<'ZONE'
$TTL 3600
@ IN SOA hq-srv.au-team.irpo. hostmaster.au-team.irpo. ( 2026121301 3600 900 604800 3600 )
  IN NS hq-srv.au-team.irpo.
1 IN PTR hq-rtr.au-team.irpo.
2 IN PTR hq-cli.au-team.irpo.
ZONE
    if grep -qE '^[[:space:]]*options[[:space:]]*\{' /etc/named.conf; then
      if grep -qE '^[[:space:]]*listen-on[[:space:]]+port[[:space:]]+53' /etc/named.conf; then
        sed -ri 's#^[[:space:]]*listen-on[[:space:]]+port[[:space:]]+53[[:space:]]*\{[^}]*\};#  listen-on port 53 { 127.0.0.1; 192.168.1.2; };#' /etc/named.conf
      else
        sed -i '/^[[:space:]]*options[[:space:]]*{/a\  listen-on port 53 { 127.0.0.1; 192.168.1.2; };' /etc/named.conf
      fi
      if grep -qE '^[[:space:]]*allow-query[[:space:]]*\{' /etc/named.conf; then
        sed -ri 's#^[[:space:]]*allow-query[[:space:]]*\{[^}]*\};#  allow-query { any; };#' /etc/named.conf
      else
        sed -i '/^[[:space:]]*options[[:space:]]*{/a\  allow-query { any; };' /etc/named.conf
      fi
      if grep -qE '^[[:space:]]*forwarders[[:space:]]*\{' /etc/named.conf; then
        sed -ri 's#^[[:space:]]*forwarders[[:space:]]*\{[^}]*\};#  forwarders { 77.88.8.8; };#' /etc/named.conf
      else
        sed -i '/^[[:space:]]*options[[:space:]]*{/a\  forwarders { 77.88.8.8; };' /etc/named.conf
      fi
      grep -qE '^[[:space:]]*recursion[[:space:]]+' /etc/named.conf || sed -i '/^[[:space:]]*options[[:space:]]*{/a\  recursion yes;' /etc/named.conf
      grep -qE '^[[:space:]]*allow-recursion[[:space:]]*\{' /etc/named.conf || sed -i '/^[[:space:]]*options[[:space:]]*{/a\  allow-recursion { any; };' /etc/named.conf
      grep -qE '^[[:space:]]*allow-transfer[[:space:]]*\{' /etc/named.conf || sed -i '/^[[:space:]]*options[[:space:]]*{/a\  allow-transfer { 192.168.4.2; };' /etc/named.conf
    else
      cat > /etc/named.conf <<'NAMED'
options { directory "/var/named"; listen-on port 53 { 127.0.0.1; 192.168.1.2; }; listen-on-v6 { none; }; allow-query { any; }; allow-recursion { any; }; recursion yes; forwarders { 77.88.8.8; }; };
NAMED
    fi
    # Repoint existing zone declarations (including included named*.conf files) to the
    # files written above, so an older zone file cannot silently keep serving stale records.
    for zconf in $(grep -RIlE 'zone[[:space:]]+"(au-team\.irpo|1\.168\.192\.in-addr\.arpa|2\.168\.192\.in-addr\.arpa)"' /etc/named* 2>/dev/null || true); do
      sed -ri '/zone[[:space:]]+"au-team\.irpo"/,/};/ s#file[[:space:]]+"[^"]+";#file "au-team.irpo.zone";#' "$zconf"
      sed -ri '/zone[[:space:]]+"1\.168\.192\.in-addr\.arpa"/,/};/ s#file[[:space:]]+"[^"]+";#file "1.168.192.rev";#' "$zconf"
      sed -ri '/zone[[:space:]]+"2\.168\.192\.in-addr\.arpa"/,/};/ s#file[[:space:]]+"[^"]+";#file "2.168.192.rev";#' "$zconf"
    done
    if ! grep -Rqs 'zone "au-team.irpo"' /etc/named* 2>/dev/null; then
      cat >> /etc/named.conf <<'NAMED'
zone "au-team.irpo" IN { type master; file "au-team.irpo.zone"; allow-update { none; }; };
NAMED
    fi
    if ! grep -Rqs 'zone "1.168.192.in-addr.arpa"' /etc/named* 2>/dev/null; then
      printf '%s\n' 'zone "1.168.192.in-addr.arpa" IN { type master; file "1.168.192.rev"; allow-update { none; }; };' >> /etc/named.conf
    fi
    if ! grep -Rqs 'zone "2.168.192.in-addr.arpa"' /etc/named* 2>/dev/null; then
      printf '%s\n' 'zone "2.168.192.in-addr.arpa" IN { type master; file "2.168.192.rev"; allow-update { none; }; };' >> /etc/named.conf
    fi
    chown root:named /var/named/au-team.irpo.zone /var/named/1.168.192.rev /var/named/2.168.192.rev
    chmod 0640 /var/named/au-team.irpo.zone /var/named/1.168.192.rev /var/named/2.168.192.rev
    restorecon -RF /var/named 2>/dev/null || true
    named-checkconf -z
    named-checkzone au-team.irpo /var/named/au-team.irpo.zone >/dev/null
    named-checkzone 1.168.192.in-addr.arpa /var/named/1.168.192.rev >/dev/null
    named-checkzone 2.168.192.in-addr.arpa /var/named/2.168.192.rev >/dev/null
    systemctl enable --now named >/dev/null
    systemctl restart named >/dev/null
    ;;
  BR-SRV)
    set_hostname_and_hosts br-srv
    ensure_eth enp0s3 manual 192.168.4.2/28 192.168.4.1
    br_srv_profile="$(profile_for_device enp0s3)"
    nmcli connection modify "$br_srv_profile" ipv4.ignore-auto-dns yes ipv4.dns 192.168.1.2 ipv4.dns-search "$DOMAIN"
    nmcli connection up "$br_srv_profile" >/dev/null || true
    ensure_user sshuser 2026 wheel
    ;;
  *) echo "Unsupported node $NODE" >&2; exit 1;;
esac

# Module 1 task: SSH on HQ-SRV and BR-SRV is limited to sshuser on TCP/2026.
if [[ "$NODE" == "HQ-SRV" || "$NODE" == "BR-SRV" ]]; then
  install -d -m 0755 /etc/ssh/sshd_config.d
  mkdir -p /etc/ssh
  printf '%s\n' 'Authorized access only' > /etc/ssh/authorized_only_banner
  chmod 0644 /etc/ssh/authorized_only_banner
  # Drop earlier Port declarations on application servers; the exam service is 2026 only.
  for f in /etc/ssh/sshd_config /etc/ssh/sshd_config.d/*.conf; do
    [[ -f "$f" ]] || continue
    sed -ri 's/^[[:space:]]*(Port|AllowUsers|MaxAuthTries|Banner|PermitRootLogin|PasswordAuthentication)[[:space:]]+/# disabled by module automation: \1 /' "$f"
  done
  if ! grep -qE '^[[:space:]]*Include[[:space:]].*sshd_config\.d' /etc/ssh/sshd_config; then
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
  if command -v semanage >/dev/null 2>&1; then
    semanage port -a -t ssh_port_t -p tcp 2026 2>/dev/null || semanage port -m -t ssh_port_t -p tcp 2026 2>/dev/null || true
  fi
  if command -v setenforce >/dev/null 2>&1; then setenforce 0 2>/dev/null || true; fi
  if [[ -f /etc/selinux/config ]]; then
    if grep -q '^SELINUX=' /etc/selinux/config; then sed -ri 's/^SELINUX=.*/SELINUX=permissive/' /etc/selinux/config
    else printf '\nSELINUX=permissive\n' >> /etc/selinux/config; fi
  fi
  if systemctl is-active --quiet firewalld 2>/dev/null; then
    firewall-cmd --permanent --add-port=2026/tcp >/dev/null
    firewall-cmd --reload >/dev/null
  fi
  sshd -t
  systemctl enable --now sshd >/dev/null
  systemctl restart sshd
  effective="$(sshd -T)"
  grep -q '^port 2026$' <<<"$effective"
  grep -q '^allowusers sshuser$' <<<"$effective"
  grep -q '^maxauthtries 2$' <<<"$effective"
  grep -q '^permitrootlogin no$' <<<"$effective"
fi
