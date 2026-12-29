#!/bin/bash
# SlowDNS resmi R18VPN — otomatis memasang kedua mesin + demux:
#   FT (dnstt umum) : slowdns UDP 5300, Ns FT = <domain>,
#      terbuka untuk semua aplikasi DNSTT.
#   R18             : slowdns-r18 UDP 5301, Ns R18 = r18.<domain>,
#      pasangan R18VPN.
#   demux           : r18dns-demux UDP 5353 memilah akhiran Ns R18
#      ke R18, selebihnya ke FT. Redirect UDP 53 -> 5353.
# Satu domain NS ditanyakan/dibaca; install ulang mempertahankan
# kedua key. Domain lama staging.<domain> dikenali dan dipindah
# menjadi r18.<domain> tanpa mengganti key.
# Non-interaktif: SLOWDNS_DOMAIN=ssh-ns...
# Generasi v4.5: qtype gabungan di kedua mesin (R18 dan FT/dnstt
# sama-sama melayani Auto/TXT/DHCID/AAAA/NULL/NS/CNAME/MX/SRV/A;
# ember besar downstream v4.4 tetap: total jawaban <=1100 B,
# payload DHCID 871 B / TXT 512 B, fallback 420 B).
# Kompatibel klien lama (qtype/format lama tetap jalan persis);
# qtype baru butuh R18VPN v1.6.63+. Key/domain lama tetap dipakai.
set -euo pipefail
REPO_RAW="${REPO_RAW:-https://raw.githubusercontent.com/rizki-18/slowdns/main}"
CONF_LIVE=/etc/slowdns
CONF_R18=/etc/slowdns-r18
UPSTREAM="${SLOWDNS_UPSTREAM:-127.0.0.1:109}"

[ "$(id -u)" = "0" ] || { echo "Jalankan sebagai root."; exit 1; }

# Key R18 adalah kunci rahasia bersama: di status hanya ditampilkan
# tersamar (6 awal + 6 akhir). Key utuh hanya bila diminta eksplisit
# untuk membuat akun: SLOWDNS_TAMPIL_KEY=1 slowdns.sh status
samarkan_key() {
  local k="$1"
  if [ "${SLOWDNS_TAMPIL_KEY:-}" = "1" ] || [ "${#k}" -le 12 ]; then
    printf '%s' "$k"
  else
    printf '%s…%s (tersamar; SLOWDNS_TAMPIL_KEY=1 untuk key utuh)' "${k:0:6}" "${k: -6}"
  fi
}
keterangan() {
  local ns_ft ns_r18 key_r18
  ns_ft="$(cat $CONF_LIVE/domain 2>/dev/null || echo '-')"
  ns_r18="$(cat $CONF_R18/domain 2>/dev/null || echo '-')"
  key_r18="$(cat $CONF_R18/server.key 2>/dev/null || echo '-')"
  echo "=============================================="
  echo "           SlowDNS FT + R18 Terpasang"
  echo "=============================================="
  echo "Ns FT     : $ns_ft"
  echo "Ns R18  : $ns_r18"
  echo "Key FT   : $(cat $CONF_LIVE/server.pub 2>/dev/null || echo '-')"
  echo "Key R18 : $(samarkan_key "$key_r18")"
  echo "Port        : 53"
  echo "=============================================="
  echo "FT untuk aplikasi DNSTT umum, R18 khusus R18VPN."
  echo "Generasi v4.5: qtype gabungan kedua mesin; qtype baru wajib R18VPN v1.6.63+ (klien lama tetap jalan)."
}

status() {
  local ada=0
  if [ -f /etc/systemd/system/slowdns.service ] || [ -f /etc/systemd/system/slowdns-r18.service ]; then
    ada=1
    keterangan
    [ -f /etc/systemd/system/slowdns.service ] && \
      echo "FT    : $(systemctl is-active slowdns 2>/dev/null || echo mati)  port 5300"
    [ -f /etc/systemd/system/slowdns-r18.service ] && \
      echo "R18   : $(systemctl is-active slowdns-r18 2>/dev/null || echo mati)  port 5301"
    [ -f /etc/systemd/system/slowdns-r18-demux.service ] && \
      echo "demux : $(systemctl is-active slowdns-r18-demux 2>/dev/null || echo mati)  port 5353 (redirect UDP 53)"
  fi
  [ "$ada" = 1 ] || echo "SlowDNS belum terpasang."
}

case "${1:-install}" in
  status) status; exit 0 ;;
  install|pasang) ;;
  *) echo "Pakai: $0 [install|status]"; exit 1 ;;
esac

# Otomatis kedua mesin + demux, tanpa pertanyaan pilihan mesin.
DOMAIN="${SLOWDNS_DOMAIN:-}"
[ -z "$DOMAIN" ] && [ -f "$CONF_LIVE/domain" ] && DOMAIN="$(head -n1 $CONF_LIVE/domain | tr -d ' \t\r\n')"
[ -z "$DOMAIN" ] && [ -f "$CONF_R18/domain" ] && DOMAIN="$(head -n1 $CONF_R18/domain | tr -d ' \t\r\n')"
# Kenali awalan lama staging. dan awalan baru r18.; domain utama tanpa awalan.
case "$DOMAIN" in staging.*) DOMAIN="${DOMAIN#staging.}" ;; r18.*) DOMAIN="${DOMAIN#r18.}" ;; esac
[ -z "$DOMAIN" ] && read -r -p "Domain NS (contoh ssh-ns.domainkamu.eu.cc): " DOMAIN
case "$DOMAIN" in staging.*) DOMAIN="${DOMAIN#staging.}" ;; r18.*) DOMAIN="${DOMAIN#r18.}" ;; esac
case "$DOMAIN" in *.*) ;; *) echo "Domain NS tidak sah."; exit 1;; esac
DOMAIN_R18="${SLOWDNS_R18_DOMAIN:-r18.$DOMAIN}"
case "$DOMAIN_R18" in staging.*) DOMAIN_R18="r18.${DOMAIN_R18#staging.}" ;; esac

case "$(uname -m)" in
  x86_64|amd64) ARCH=amd64 ;;
  aarch64|arm64)
    echo "SlowDNS belum bisa dipasang di arm64: binary demux (r18dns-demux) untuk arm64 belum tersedia."
    echo "Pakai VPS x86_64/amd64 untuk SlowDNS FT+R18+demux."
    exit 1 ;;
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

if true; then # FT (dnstt umum)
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

if true; then # R18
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

if true; then # demux
  install -m 755 "$TMP/r18dns-demux-linux-$ARCH" /usr/local/bin/r18dns-demux
  cat > /etc/systemd/system/slowdns-r18-demux.service <<EOF
[Unit]
Description=SlowDNS R18 DNS demux r18/FT
After=network-online.target slowdns.service slowdns-r18.service
Wants=network-online.target

[Service]
ExecStart=/usr/local/bin/r18dns-demux -listen :5353 -staging-suffix $DOMAIN_R18 -staging 127.0.0.1:5301 -live 127.0.0.1:5300
Restart=always
RestartSec=3
LimitNOFILE=65535

[Install]
WantedBy=multi-user.target
EOF
  PORT=5353; UNITS="slowdns slowdns-r18 slowdns-r18-demux"
fi

# Redirect tunggal UDP 53 -> demux, idempoten.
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
echo "SlowDNS FT + R18 + demux terpasang. Backup: $BK"
status
