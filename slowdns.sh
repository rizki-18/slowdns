#!/bin/bash
# SlowDNS R18 — pasangan client/server sendiri.
# Qtype TXT/DHCID/AAAA, auto memilih ms tercepat di awal.
set -euo pipefail
REPO_RAW="${REPO_RAW:-https://raw.githubusercontent.com/rizki-18/slowdns/main}"
CONF_DIR="/etc/slowdns"
BIN_PATH="/usr/local/bin/slowdns-r18"
UNIT_PATH="/etc/systemd/system/slowdns.service"
PORT="5300"

[ "$(id -u)" = "0" ] || { echo "Jalankan sebagai root."; exit 1; }

status() {
  echo "Service : $(systemctl is-active slowdns 2>/dev/null || true)"
  echo "Domain NS: $(cat "$CONF_DIR/domain" 2>/dev/null || echo '-')"
  echo "Key      : $(cat "$CONF_DIR/server.key" 2>/dev/null || echo '-')"
  echo "Qtype    : TXT / DHCID / AAAA (auto tercepat)"
}

case "${1:-install}" in
  status) status; exit 0 ;;
  install) ;;
  *) echo "Pakai: $0 [install|status]"; exit 1 ;;
esac

DOMAIN="${SLOWDNS_DOMAIN:-}"
if [ -z "$DOMAIN" ] && [ -f "$CONF_DIR/domain" ]; then
  DOMAIN="$(head -n1 "$CONF_DIR/domain" | tr -d ' \t\r\n')"
fi
if [ -z "$DOMAIN" ]; then
  read -r -p "Domain NS (contoh ssh-ns.domainkamu.eu.cc): " DOMAIN < /dev/tty
fi
case "$DOMAIN" in *.*) ;; *) echo "Domain NS tidak sah."; exit 1;; esac

UPSTREAM="${SLOWDNS_UPSTREAM:-127.0.0.1:109}"
case "$(uname -m)" in
  x86_64|amd64) FILE="slowdns-server-linux-amd64" ;;
  aarch64|arm64) FILE="slowdns-server-linux-arm64" ;;
  *) echo "Arsitektur tidak didukung: $(uname -m)"; exit 1 ;;
esac

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
if [ -n "${SLOWDNS_BINARY:-}" ]; then
  cp "$SLOWDNS_BINARY" "$TMP/$FILE"
else
  curl -fsSL --retry 3 -o "$TMP/$FILE" "$REPO_RAW/$FILE"
  curl -fsSL --retry 3 -o "$TMP/SHA256SUMS" "$REPO_RAW/SHA256SUMS"
  (cd "$TMP" && grep " $FILE\$" SHA256SUMS | sha256sum -c -)
fi

TS="$(date +%Y%m%d-%H%M%S)"; BK="/var/backups/slowdns-r18-$TS"
mkdir -p "$BK" "$CONF_DIR"; chmod 700 "$BK" "$CONF_DIR"
for f in "$BIN_PATH" "$UNIT_PATH" "$CONF_DIR/domain" "$CONF_DIR/server.key" "$CONF_DIR/server.pub"; do
  [ -e "$f" ] && cp -a "$f" "$BK/" || true
done
iptables-save > "$BK/iptables.rules" 2>/dev/null || true

if [ -n "${SLOWDNS_KEY_FILE:-}" ]; then
  install -m 600 "$SLOWDNS_KEY_FILE" "$CONF_DIR/server.key"
elif [ ! -s "$CONF_DIR/server.key" ]; then
  # Key lama dnstt berupa biner; buat passphrase R18 baru bila belum ada.
  head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n' > "$CONF_DIR/server.key"
  echo >> "$CONF_DIR/server.key"
fi
chmod 600 "$CONF_DIR/server.key"
printf '%s\n' "$DOMAIN" > "$CONF_DIR/domain"
# Kompatibilitas menu lama yang membaca server.pub.
cp "$CONF_DIR/server.key" "$CONF_DIR/server.pub"; chmod 600 "$CONF_DIR/server.pub"

install -m 755 "$TMP/$FILE" "$BIN_PATH.new"; mv "$BIN_PATH.new" "$BIN_PATH"
cat > "$UNIT_PATH" <<EOF
[Unit]
Description=SlowDNS R18 (TXT/DHCID/AAAA)
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
ExecStart=$BIN_PATH -listen :$PORT -domain $DOMAIN -target $UPSTREAM -key-file $CONF_DIR/server.key
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

# Redirect UDP 53 ke server R18. Hapus redirect lama ke 5300/5353 dulu.
while iptables -t nat -C PREROUTING -p udp --dport 53 -j REDIRECT --to-ports 5353 2>/dev/null; do
  iptables -t nat -D PREROUTING -p udp --dport 53 -j REDIRECT --to-ports 5353
done
while iptables -t nat -C PREROUTING -p udp --dport 53 -j REDIRECT --to-ports 5300 2>/dev/null; do
  iptables -t nat -D PREROUTING -p udp --dport 53 -j REDIRECT --to-ports 5300
done
iptables -t nat -A PREROUTING -p udp --dport 53 -j REDIRECT --to-ports "$PORT"
iptables -C INPUT -p udp --dport "$PORT" -j ACCEPT 2>/dev/null || \
  iptables -A INPUT -p udp --dport "$PORT" -j ACCEPT

systemctl daemon-reload
systemctl enable slowdns >/dev/null
systemctl restart slowdns
sleep 2
systemctl is-active slowdns
echo "SlowDNS R18 terpasang."
echo "Backup: $BK"
status
