#!/bin/bash
# SlowDNS resmi R18VPN — satu host NS, pilihan mesin saat install:
#   1) R18 saja (bawaan): slowdns-r18 UDP 5301, domain NS tunggal,
#      pasangan R18VPN, redirect UDP 53 -> 5301.
#   2) dnstt umum saja  : slowdns UDP 5300, terbuka untuk semua aplikasi,
#      redirect UDP 53 -> 5300.
#   3) Keduanya + demux : dnstt 5300 domain live, R18 5301 domain
#      staging.<live>, demux 5353 memilah akhiran, redirect 53 -> 5353.
# Non-interaktif: SLOWDNS_MODE=r18|dnstt|keduanya SLOWDNS_DOMAIN=ssh-ns...
set -euo pipefail
REPO_RAW="${REPO_RAW:-https://raw.githubusercontent.com/rizki-18/slowdns/main}"
CONF_LIVE=/etc/slowdns
CONF_R18=/etc/slowdns-r18
UPSTREAM="${SLOWDNS_UPSTREAM:-127.0.0.1:109}"

[ "$(id -u)" = "0" ] || { echo "Jalankan sebagai root."; exit 1; }

status() {
  local ada=0
  if [ -f /etc/systemd/system/slowdns-r18.service ]; then
    ada=1
    echo "SlowDNS R18: $(systemctl is-active slowdns-r18 2>/dev/null || echo mati)  Host-NS $(cat $CONF_R18/domain 2>/dev/null || echo '-')  port 5301"
    echo "Key R18 ada di $CONF_R18/server.key (isi ke kolom Key SlowDNS R18VPN, jangan disebar)"
  fi
  if [ -f /etc/systemd/system/slowdns.service ]; then
    ada=1
    echo "dnstt umum : $(systemctl is-active slowdns 2>/dev/null || echo mati)  Host-NS $(cat $CONF_LIVE/domain 2>/dev/null || echo '-')  port 5300"
    echo "Pubkey dnstt: $(cat $CONF_LIVE/server.pub 2>/dev/null || echo '-')"
  fi
  if [ -f /etc/systemd/system/slowdns-r18-demux.service ]; then
    echo "demux      : $(systemctl is-active slowdns-r18-demux 2>/dev/null || echo mati)  port 5353 (redirect UDP 53)"
  fi
  [ "$ada" = 1 ] || echo "SlowDNS belum terpasang."
}

case "${1:-install}" in
  status) status; exit 0 ;;
  install|pasang) ;;
  *) echo "Pakai: $0 [install|status]"; exit 1 ;;
esac

MODE="${SLOWDNS_MODE:-}"
if [ -z "$MODE" ]; then
  if [ -t 0 ] || [ -e /dev/tty ]; then
    echo "Pilih mesin SlowDNS:"
    echo "  [1] R18 saja (bawaan, satu Host-NS, pasangan R18VPN)"
    echo "  [2] dnstt umum saja (terbuka untuk semua aplikasi)"
    echo "  [3] Keduanya + demux (dua Host-NS)"
    read -r -p "Pilihan [1]: " PILIH < /dev/tty || PILIH=""
    case "${PILIH:-1}" in
      1) MODE=r18 ;; 2) MODE=dnstt ;; 3) MODE=keduanya ;;
      *) echo "Pilihan tidak sah."; exit 1 ;;
    esac
  else
    MODE=r18
  fi
fi
case "$MODE" in r18|dnstt|keduanya) ;; *) echo "SLOWDNS_MODE tidak sah: $MODE"; exit 1 ;; esac

DOMAIN="${SLOWDNS_DOMAIN:-}"
[ -z "$DOMAIN" ] && [ -f "$CONF_R18/domain" ] && DOMAIN="$(head -n1 $CONF_R18/domain | tr -d ' \t\r\n')"
case "$DOMAIN" in staging.*) DOMAIN="${DOMAIN#staging.}" ;; esac
[ -z "$DOMAIN" ] && [ -f "$CONF_LIVE/domain" ] && DOMAIN="$(head -n1 $CONF_LIVE/domain | tr -d ' \t\r\n')"
[ -z "$DOMAIN" ] && read -r -p "Domain NS (contoh ssh-ns.domainkamu.eu.cc): " DOMAIN < /dev/tty
case "$DOMAIN" in *.*) ;; *) echo "Domain NS tidak sah."; exit 1;; esac
STAGING="${SLOWDNS_STAGING_DOMAIN:-staging.$DOMAIN}"
if [ "$MODE" = keduanya ]; then DOMAIN_R18="$STAGING"; else DOMAIN_R18="$DOMAIN"; fi

case "$(uname -m)" in
  x86_64|amd64) ARCH=amd64 ;;
  aarch64|arm64) ARCH=arm64 ;;
  *) echo "Arsitektur tidak didukung: $(uname -m)"; exit 1 ;;
esac
FILES=""
[ "$MODE" != r18 ] && FILES="$FILES slowdns-dnstt-linux-$ARCH"
[ "$MODE" != dnstt ] && FILES="$FILES slowdns-r18-linux-$ARCH"
[ "$MODE" = keduanya ] && FILES="$FILES r18dns-demux-linux-$ARCH"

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

# Bersihkan mesin yang tidak dipilih (berpindah pilihan tidak menyisakan sisa).
hapus_mesin() { # unit binary conf
  systemctl stop "$1" 2>/dev/null || true
  systemctl disable "$1" 2>/dev/null || true
  rm -f "/etc/systemd/system/$1.service" "$2"
  [ -n "${3:-}" ] && rm -rf "$3"
}
[ "$MODE" = r18 ] && { hapus_mesin slowdns /usr/local/bin/slowdns "$CONF_LIVE"; hapus_mesin slowdns-r18-demux /usr/local/bin/r18dns-demux; }
[ "$MODE" = dnstt ] && { hapus_mesin slowdns-r18 /usr/local/bin/slowdns-r18 "$CONF_R18"; hapus_mesin slowdns-r18-demux /usr/local/bin/r18dns-demux; }

if [ "$MODE" != r18 ]; then
  id slowdns >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin slowdns
  mkdir -p "$CONF_LIVE"; chown root:slowdns "$CONF_LIVE"; chmod 750 "$CONF_LIVE"
  install -m 755 "$TMP/slowdns-dnstt-linux-$ARCH" /usr/local/bin/slowdns
  printf '%s\n' "$DOMAIN" > "$CONF_LIVE/domain"
  if [ ! -s "$CONF_LIVE/server.key" ]; then
    /usr/local/bin/slowdns -gen-key -privkey-file "$CONF_LIVE/server.key" -pubkey-file "$CONF_LIVE/server.pub"
  fi
  chown slowdns:slowdns "$CONF_LIVE/server.key"; chmod 600 "$CONF_LIVE/server.key"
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
fi

if [ "$MODE" != dnstt ]; then
  mkdir -p "$CONF_R18"; chmod 700 "$CONF_R18"
  install -m 755 "$TMP/slowdns-r18-linux-$ARCH" /usr/local/bin/slowdns-r18
  printf '%s\n' "$DOMAIN_R18" > "$CONF_R18/domain"
  [ -s "$CONF_R18/server.key" ] || { head -c 24 /dev/urandom | od -An -tx1 | tr -d ' \n' > "$CONF_R18/server.key"; echo >> "$CONF_R18/server.key"; }
  chmod 600 "$CONF_R18/server.key"
  cat > /etc/systemd/system/slowdns-r18.service <<EOF
[Unit]
Description=SlowDNS R18 (pasangan R18VPN)
After=network-online.target
Wants=network-online.target

[Service]
ExecStart=/usr/local/bin/slowdns-r18 -listen :5301 -domain $DOMAIN_R18 -target $UPSTREAM -key-file $CONF_R18/server.key
Restart=always
RestartSec=3
LimitNOFILE=65535

[Install]
WantedBy=multi-user.target
EOF
fi

if [ "$MODE" = keduanya ]; then
  install -m 755 "$TMP/r18dns-demux-linux-$ARCH" /usr/local/bin/r18dns-demux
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
  PORT=5353; UNITS="slowdns slowdns-r18 slowdns-r18-demux"
elif [ "$MODE" = r18 ]; then
  PORT=5301; UNITS="slowdns-r18"
else
  PORT=5300; UNITS="slowdns"
fi

# Redirect tunggal UDP 53 -> port mesin terpilih, idempoten.
for p in 5300 5301 5353; do
  while iptables -t nat -C PREROUTING -p udp --dport 53 -j REDIRECT --to-ports "$p" 2>/dev/null; do
    iptables -t nat -D PREROUTING -p udp --dport 53 -j REDIRECT --to-ports "$p"
  done
done
iptables -t nat -I PREROUTING 1 -p udp --dport 53 -j REDIRECT --to-ports "$PORT"
iptables -C INPUT -p udp --dport "$PORT" -j ACCEPT 2>/dev/null \
  || iptables -I INPUT 1 -p udp --dport "$PORT" -j ACCEPT
mkdir -p /etc/iptables
iptables-save > /etc/iptables/rules.v4

systemctl daemon-reload
systemctl enable $UNITS >/dev/null
systemctl restart $UNITS
sleep 2
systemctl is-active $UNITS
echo "SlowDNS terpasang (mode: $MODE). Backup: $BK"
status
