#!/bin/bash
# SlowDNS resmi R18VPN — susunan demux (idempoten):
#   dnstt umum   : /usr/local/bin/slowdns      UDP 5300, domain live
#   R18 staging  : /usr/local/bin/slowdns-r18  UDP 5301, staging.<live>
#   demux        : /usr/local/bin/r18dns-demux UDP 5353, memilah akhiran
#   redirect NAT : UDP 53 -> 5353 (tunggal)
set -euo pipefail
REPO_RAW="${REPO_RAW:-https://raw.githubusercontent.com/rizki-18/slowdns/main}"
CONF_LIVE=/etc/slowdns
CONF_R18=/etc/slowdns-r18
UPSTREAM="${SLOWDNS_UPSTREAM:-127.0.0.1:109}"

[ "$(id -u)" = "0" ] || { echo "Jalankan sebagai root."; exit 1; }

status() {
  echo "dnstt umum : $(systemctl is-active slowdns 2>/dev/null || echo mati)  domain $(cat $CONF_LIVE/domain 2>/dev/null || echo '-')  port 5300"
  echo "R18 staging: $(systemctl is-active slowdns-r18 2>/dev/null || echo mati)  domain $(cat $CONF_R18/domain 2>/dev/null || echo '-')  port 5301"
  echo "demux      : $(systemctl is-active slowdns-r18-demux 2>/dev/null || echo mati)  port 5353 (redirect UDP 53)"
  echo "Pubkey dnstt: $(cat $CONF_LIVE/server.pub 2>/dev/null || echo '-')"
  echo "Key R18 ada di $CONF_R18/server.key (isi ke kolom Key SlowDNS R18VPN, jangan disebar)"
}

case "${1:-install}" in
  status) status; exit 0 ;;
  install|pasang) ;;
  *) echo "Pakai: $0 [install|status]"; exit 1 ;;
esac

DOMAIN="${SLOWDNS_DOMAIN:-}"
[ -z "$DOMAIN" ] && [ -f "$CONF_LIVE/domain" ] && DOMAIN="$(head -n1 $CONF_LIVE/domain | tr -d ' \t\r\n')"
[ -z "$DOMAIN" ] && read -r -p "Domain NS live (contoh ssh-ns.domainkamu.eu.cc): " DOMAIN < /dev/tty
case "$DOMAIN" in *.*) ;; *) echo "Domain NS tidak sah."; exit 1;; esac
STAGING="${SLOWDNS_STAGING_DOMAIN:-staging.$DOMAIN}"

case "$(uname -m)" in
  x86_64|amd64) ARCH=amd64 ;;
  aarch64|arm64) ARCH=arm64 ;;
  *) echo "Arsitektur tidak didukung: $(uname -m)"; exit 1 ;;
esac
FILES="slowdns-dnstt-linux-$ARCH slowdns-r18-linux-$ARCH r18dns-demux-linux-$ARCH"

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
curl -fsSL --retry 3 -o "$TMP/SHA256SUMS" "$REPO_RAW/SHA256SUMS"
for f in $FILES; do
  curl -fsSL --retry 3 -o "$TMP/$f" "$REPO_RAW/$f"
  (cd "$TMP" && grep " $f\$" SHA256SUMS | sha256sum -c -)
done

TS="$(date +%Y%m%d-%H%M%S)"; BK="/var/backups/slowdns-rapi-$TS"
mkdir -p "$BK"; chmod 700 "$BK"
for f in /usr/local/bin/slowdns /usr/local/bin/slowdns-r18 /usr/local/bin/r18dns-demux \
         /etc/systemd/system/slowdns.service /etc/systemd/system/slowdns-r18.service \
         /etc/systemd/system/slowdns-r18-demux.service; do
  [ -e "$f" ] && cp -a "$f" "$BK/" || true
done
[ -d "$CONF_LIVE" ] && cp -a "$CONF_LIVE" "$BK/etc-slowdns" || true
[ -d "$CONF_R18" ] && cp -a "$CONF_R18" "$BK/etc-slowdns-r18" || true
iptables-save > "$BK/iptables.rules" 2>/dev/null || true

id slowdns >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin slowdns
mkdir -p "$CONF_LIVE" "$CONF_R18"; chmod 700 "$CONF_R18"
chown root:slowdns "$CONF_LIVE"; chmod 750 "$CONF_LIVE"
install -m 755 "$TMP/slowdns-dnstt-linux-$ARCH" /usr/local/bin/slowdns
install -m 755 "$TMP/slowdns-r18-linux-$ARCH" /usr/local/bin/slowdns-r18
install -m 755 "$TMP/r18dns-demux-linux-$ARCH" /usr/local/bin/r18dns-demux

printf '%s\n' "$DOMAIN" > "$CONF_LIVE/domain"
printf '%s\n' "$STAGING" > "$CONF_R18/domain"
if [ ! -s "$CONF_LIVE/server.key" ]; then
  /usr/local/bin/slowdns -gen-key -privkey-file "$CONF_LIVE/server.key" -pubkey-file "$CONF_LIVE/server.pub"
fi
chown slowdns:slowdns "$CONF_LIVE/server.key"; chmod 600 "$CONF_LIVE/server.key"
[ -s "$CONF_R18/server.key" ] || { head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n' > "$CONF_R18/server.key"; echo >> "$CONF_R18/server.key"; }
chmod 600 "$CONF_R18/server.key"

cat > /etc/systemd/system/slowdns.service <<EOF
[Unit]
Description=SlowDNS server (dnstt) - terbuka untuk semua aplikasi
After=network-online.target
Wants=network-online.target

[Service]
User=slowdns
ExecStart=/usr/local/bin/slowdns -udp :5300 -privkey-file $CONF_LIVE/server.key -mtu 1232 -record-queue 2048 $DOMAIN $UPSTREAM
Environment=SLOWDNS_KCP_WINDOW=3072
Environment=SLOWDNS_KCP_INTERVAL=10
Environment=SLOWDNS_KCP_ACK_NODELAY=1
Environment=GOGC=300
Restart=always
RestartSec=3
LimitNOFILE=65535

[Install]
WantedBy=multi-user.target
EOF

cat > /etc/systemd/system/slowdns-r18.service <<EOF
[Unit]
Description=SlowDNS R18 staging (pasangan R18VPN)
After=network-online.target
Wants=network-online.target

[Service]
ExecStart=/usr/local/bin/slowdns-r18 -listen :5301 -domain $STAGING -target $UPSTREAM -key-file $CONF_R18/server.key
Restart=always
RestartSec=3
LimitNOFILE=65535

[Install]
WantedBy=multi-user.target
EOF

cat > /etc/systemd/system/slowdns-r18-demux.service <<EOF
[Unit]
Description=SlowDNS R18 DNS demux staging/live
After=network-online.target slowdns.service slowdns-r18.service
Wants=network-online.target

[Service]
ExecStart=/usr/local/bin/r18dns-demux -listen :5353 -staging-suffix $STAGING -staging 127.0.0.1:5301 -live 127.0.0.1:5300
Restart=always
RestartSec=3
LimitNOFILE=65535

[Install]
WantedBy=multi-user.target
EOF

# Redirect tunggal UDP 53 -> 5353, idempoten, hapus sisa 5300/dobel.
while iptables -t nat -C PREROUTING -p udp --dport 53 -j REDIRECT --to-ports 5300 2>/dev/null; do
  iptables -t nat -D PREROUTING -p udp --dport 53 -j REDIRECT --to-ports 5300
done
iptables -t nat -C PREROUTING -p udp --dport 53 -j REDIRECT --to-ports 5353 2>/dev/null \
  || iptables -t nat -I PREROUTING 1 -p udp --dport 53 -j REDIRECT --to-ports 5353
iptables -C INPUT -p udp --dport 5353 -j ACCEPT 2>/dev/null \
  || iptables -I INPUT 1 -p udp --dport 5353 -j ACCEPT
mkdir -p /etc/iptables
iptables-save > /etc/iptables/rules.v4

systemctl daemon-reload
systemctl enable slowdns slowdns-r18 slowdns-r18-demux >/dev/null
systemctl restart slowdns slowdns-r18 slowdns-r18-demux
sleep 2
systemctl is-active slowdns slowdns-r18 slowdns-r18-demux
echo "SlowDNS demux terpasang. Backup: $BK"
status
