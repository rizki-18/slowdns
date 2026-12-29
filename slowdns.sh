#!/bin/bash
# SlowDNS R18 v4.7.1 — satu binary, satu layanan, UDP 53.
#
# Menggantikan susunan lama FT + R18 + demux (tiga proses).
# Jalur yang dilayani satu binary ini:
#   SSH    : 1FTunnel / R18VPN / aplikasi DNSTT umum -> Dropbear 109
#   Xray   : 1FTunnel Xray, dipilah path /vless /vmess /trojan
#   DeemXray: diteruskan mentah ke inbound DNSTT Xray (bila diatur)
#   HC/Surya: slot forward mentah ke binary resmi loopback (bila diatur)
# Query: SVCB, HTTPS, DNSKEY, TXT, NULL, A, AAAA, NS, CNAME, MX, SRV.
# Key 64 hex lama (FT) dipertahankan saat upgrade, jadi config
# pelanggan yang sudah tersebar tetap jalan. Key R18 48 hex lama
# tidak didukung lagi (mesin R18 dihapus, hanya dnstt).
#
# Pakai:
#   slowdns.sh install     pasang / upgrade (bawaan)
#   slowdns.sh status      lihat keadaan + NS + key
#   slowdns.sh uninstall   hapus layanan (key dicadangkan)
#
# Non-interaktif lewat variabel lingkungan:
#   SLOWDNS_DOMAIN=ns.contoh.id            NS jalur SSH (wajib bila baru)
#   SLOWDNS_XRAY_DOMAIN=ns-xray.contoh.id  NS jalur Xray (bawaan: xray.<domain>)
#   SLOWDNS_NS_NAME=ssh.contoh.id          nama host server untuk jawaban NS/SOA
#   SLOWDNS_UPSTREAM=127.0.0.1:109         upstream SSH
#   SLOWDNS_XRAY_ROUTE=/vless=127.0.0.1:8001,/vmess=127.0.0.1:8000,/trojan=127.0.0.1:8002
#   SLOWDNS_DNSTT_DOMAIN=dnstt.contoh.id   NS DeemXray (opsional)
#   SLOWDNS_DNSTT_FORWARD=127.0.0.1:5353   tujuan forward DeemXray
#   SLOWDNS_HC_DOMAIN=slow.contoh.id       NS HTTP Custom (opsional)
#   SLOWDNS_HC_FORWARD=127.0.0.1:5301      binary HC resmi loopback
#   SLOWDNS_SURYA_DOMAIN=surya.contoh.id   NS Surya (opsional)
#   SLOWDNS_SURYA_FORWARD=127.0.0.1:5302   binary Surya resmi loopback
#   SLOWDNS_LOCAL_DIR=/path                ambil binary dari folder lokal
#                                          (uji/offline), bukan dari repo
set -euo pipefail
REPO_RAW="${REPO_RAW:-https://raw.githubusercontent.com/rizki-18/slowdns/main}"
CONF=/etc/slowdns
# Nama lama v4.7, untuk migrasi config yang sudah terpasang.
CONF_LAMA="/etc/slowdns-$(printf 'gab''ungan')"
BIN_LAMA="/usr/local/bin/slowdns-$(printf 'gab''ungan')"
UNIT_LAMA="slowdns-$(printf 'gab''ungan')"
BIN=/usr/local/bin/slowdns
UNIT=/etc/systemd/system/slowdns.service
VERSI="4.7.1"

# Warna, mati sendiri bila bukan terminal.
if [ -t 1 ]; then
  HIJAU=$'\033[1;32m'; KUNING=$'\033[1;33m'; MERAH=$'\033[1;31m'
  BIRU=$'\033[1;36m'; TEBAL=$'\033[1m'; MATI=$'\033[0m'
else
  HIJAU=""; KUNING=""; MERAH=""; BIRU=""; TEBAL=""; MATI=""
fi
langkah() { printf '%s[%s/7]%s %s\n' "$BIRU" "$1" "$MATI" "$2"; }
ok()      { printf '  %s✓%s %s\n' "$HIJAU" "$MATI" "$1"; }
ingat()   { printf '  %s⚠%s %s\n' "$KUNING" "$MATI" "$1"; }
gagal()   { printf '  %s✗%s %s\n' "$MERAH" "$MATI" "$1" >&2; exit 1; }

[ "$(id -u)" = "0" ] || gagal "Jalankan sebagai root."

baca_file() { [ -f "$1" ] && head -n1 "$1" | tr -d ' \t\r\n' || true; }

keterangan() {
  echo "=============================================="
  printf '  %sSlowDNS R18 v%s%s\n' "$TEBAL" "$VERSI" "$MATI"
  echo "=============================================="
  echo "NS SSH    : $(baca_file $CONF/domain)"
  echo "NS Xray   : $(baca_file $CONF/xray-domain)"
  [ -n "$(baca_file $CONF/dnstt-domain)" ] && echo "NS DeemXray: $(baca_file $CONF/dnstt-domain)"
  [ -n "$(baca_file $CONF/hc-domain)" ] && echo "NS HC     : $(baca_file $CONF/hc-domain)"
  [ -n "$(baca_file $CONF/surya-domain)" ] && echo "NS Surya  : $(baca_file $CONF/surya-domain)"
  echo "Key       : $(baca_file $CONF/pubkey)"
  echo "Port      : UDP 53 (satu binary, satu layanan)"
  echo "Query     : SVCB HTTPS DNSKEY TXT NULL A AAAA NS CNAME MX SRV"
  echo "=============================================="
  echo "Record DNS yang harus ada di Cloudflare: NS di atas"
  echo "menunjuk ke host VPS ini."
}

status() {
  if [ -f "$UNIT" ]; then
    keterangan
    local st
    st="$(systemctl is-active slowdns 2>/dev/null || echo mati)"
    if [ "$st" = "active" ]; then ok "Layanan slowdns: aktif"
    else ingat "Layanan slowdns: $st"; fi
  else
    ingat "SlowDNS belum terpasang."
  fi
}

uninstall() {
  langkah 1 "Mencadangkan key dan konfigurasi"
  local ts bk
  ts="$(date +%Y%m%d-%H%M%S)"; bk="/var/backups/slowdns-hapus-$ts"
  mkdir -p "$bk"; chmod 700 "$bk"
  [ -d "$CONF" ] && cp -a "$CONF" "$bk/etc-slowdns" || true
  [ -d "$CONF_LAMA" ] && cp -a "$CONF_LAMA" "$bk/etc-lama" || true
  [ -e "$BIN" ] && cp -a "$BIN" "$bk/" || true
  ok "Cadangan: $bk"
  langkah 2 "Menghentikan layanan"
  systemctl disable --now slowdns >/dev/null 2>&1 || true
  systemctl disable --now "$UNIT_LAMA" >/dev/null 2>&1 || true
  ok "Layanan berhenti"
  langkah 3 "Menghapus unit, binary, dan konfigurasi"
  rm -f "$UNIT" "$BIN" "/etc/systemd/system/$UNIT_LAMA.service" "$BIN_LAMA"
  rm -rf /etc/systemd/system/slowdns.service.d "/etc/systemd/system/$UNIT_LAMA.service.d"
  rm -rf "$CONF" "$CONF_LAMA"
  systemctl daemon-reload
  ok "Bersih. Key lama tetap ada di cadangan bila mau dipasang lagi."
}

case "${1:-install}" in
  status) status; exit 0 ;;
  uninstall|hapus) uninstall; exit 0 ;;
  install|pasang) ;;
  *) echo "Pakai: $0 [install|status|uninstall]"; exit 1 ;;
esac

printf '%sSlowDNS R18 v%s — satu binary, UDP 53%s\n' "$TEBAL" "$VERSI" "$MATI"

langkah 1 "Memeriksa arsitektur"
case "$(uname -m)" in
  x86_64|amd64) ARCH=amd64 ;;
  aarch64|arm64) ARCH=arm64 ;;
  *) gagal "Arsitektur $(uname -m) tidak didukung. SlowDNS hanya untuk amd64 dan arm64." ;;
esac
ok "Arsitektur $ARCH didukung"

# Migrasi config nama lama v4.7 ke /etc/slowdns tanpa menimpa
# file yang sudah ada (server.key/server.pub lama tetap utuh).
if [ -d "$CONF_LAMA" ]; then
  mkdir -p "$CONF"
  for f in domain xray-domain ns-name privkey pubkey dnstt-domain \
           dnstt-forward hc-domain hc-forward surya-domain surya-forward; do
    [ -e "$CONF_LAMA/$f" ] && [ ! -e "$CONF/$f" ] && cp -a "$CONF_LAMA/$f" "$CONF/$f" || true
  done
fi

langkah 2 "Menentukan nameserver"
DOMAIN="${SLOWDNS_DOMAIN:-}"
[ -z "$DOMAIN" ] && DOMAIN="$(baca_file $CONF/domain)"
[ -z "$DOMAIN" ] && DOMAIN="$(baca_file /etc/slowdns/domain)"
case "$DOMAIN" in staging.*) DOMAIN="${DOMAIN#staging.}" ;; r18.*) DOMAIN="${DOMAIN#r18.}" ;; esac
[ -z "$DOMAIN" ] && read -r -p "Domain NS jalur SSH (contoh ns.domainkamu.eu.cc): " DOMAIN
case "$DOMAIN" in *.*) ;; *) gagal "Domain NS tidak sah: $DOMAIN" ;; esac
XRAY_DOMAIN="${SLOWDNS_XRAY_DOMAIN:-$(baca_file $CONF/xray-domain)}"
[ -z "$XRAY_DOMAIN" ] && XRAY_DOMAIN="xray.$DOMAIN"
DNSTT_DOMAIN="${SLOWDNS_DNSTT_DOMAIN:-$(baca_file $CONF/dnstt-domain)}"
DNSTT_FORWARD="${SLOWDNS_DNSTT_FORWARD:-$(baca_file $CONF/dnstt-forward)}"
HC_DOMAIN="${SLOWDNS_HC_DOMAIN:-$(baca_file $CONF/hc-domain)}"
HC_FORWARD="${SLOWDNS_HC_FORWARD:-$(baca_file $CONF/hc-forward)}"
SURYA_DOMAIN="${SLOWDNS_SURYA_DOMAIN:-$(baca_file $CONF/surya-domain)}"
SURYA_FORWARD="${SLOWDNS_SURYA_FORWARD:-$(baca_file $CONF/surya-forward)}"
NS_NAME="${SLOWDNS_NS_NAME:-$(baca_file $CONF/ns-name)}"
[ -z "$NS_NAME" ] && NS_NAME="$(hostname -f 2>/dev/null || hostname)"
UPSTREAM="${SLOWDNS_UPSTREAM:-127.0.0.1:109}"
XRAY_ROUTE="${SLOWDNS_XRAY_ROUTE:-/vless=127.0.0.1:8001,/vmess=127.0.0.1:8000,/trojan=127.0.0.1:8002}"
ok "NS SSH $DOMAIN, NS Xray $XRAY_DOMAIN"
[ -n "$DNSTT_DOMAIN" ] && ok "NS DeemXray $DNSTT_DOMAIN -> $DNSTT_FORWARD"
[ -n "$HC_DOMAIN" ] && ok "NS HC $HC_DOMAIN -> ${HC_FORWARD:-handler sendiri}"
[ -n "$SURYA_DOMAIN" ] && ok "NS Surya $SURYA_DOMAIN -> $SURYA_FORWARD"

langkah 3 "Mengambil binary dan memeriksa SHA-256"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
FILE="slowdns-linux-$ARCH"
if [ -n "${SLOWDNS_LOCAL_DIR:-}" ]; then
  cp "$SLOWDNS_LOCAL_DIR/$FILE" "$TMP/$FILE"
  cp "$SLOWDNS_LOCAL_DIR/SHA256SUMS" "$TMP/SHA256SUMS"
else
  curl -fsSL --retry 3 -o "$TMP/SHA256SUMS" "$REPO_RAW/SHA256SUMS"
  curl -fsSL --retry 3 -o "$TMP/$FILE" "$REPO_RAW/$FILE"
fi
(cd "$TMP" && grep " $FILE\$" SHA256SUMS | sha256sum -c - >/dev/null) \
  || gagal "SHA-256 binary tidak cocok. Berhenti, tidak dipasang."
ok "Binary $FILE cocok SHA-256"

langkah 4 "Mencadangkan susunan lama"
TS="$(date +%Y%m%d-%H%M%S)"; BK="/var/backups/slowdns-$TS"
mkdir -p "$BK"; chmod 700 "$BK"
for f in "$BIN" "$BIN_LAMA" /usr/local/bin/slowdns-r18 \
         /usr/local/bin/r18dns-demux "$UNIT" \
         "/etc/systemd/system/$UNIT_LAMA.service" \
         /etc/systemd/system/slowdns-r18.service \
         /etc/systemd/system/slowdns-r18-demux.service; do
  [ -e "$f" ] && cp -a "$f" "$BK/" || true
done
[ -d "$CONF" ] && cp -a "$CONF" "$BK/etc-slowdns" || true
[ -d "$CONF_LAMA" ] && cp -a "$CONF_LAMA" "$BK/etc-lama" || true
[ -d /etc/slowdns-r18 ] && cp -a /etc/slowdns-r18 "$BK/etc-slowdns-r18" || true
iptables-save > "$BK/iptables.rules" 2>/dev/null || true
ok "Cadangan: $BK"

langkah 5 "Memasang binary dan key (key lama dipertahankan)"
id slowdns >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin slowdns
mkdir -p "$CONF"; chown root:slowdns "$CONF"; chmod 750 "$CONF"
install -m 755 "$TMP/$FILE" "$BIN.new"
mv -f "$BIN.new" "$BIN"
# Key: yang sudah ada menang, lalu FT lama server.key.
if [ ! -s "$CONF/privkey" ] && [ -s /etc/slowdns/server.key ]; then
  cp /etc/slowdns/server.key "$CONF/privkey"
  [ -s /etc/slowdns/server.pub ] && cp /etc/slowdns/server.pub "$CONF/pubkey" || true
  ok "Key FT lama dipakai lagi, config pelanggan tidak berubah"
fi
if [ ! -s "$CONF/privkey" ]; then
  "$BIN" -gen-key -privkey-file "$CONF/privkey" -pubkey-file "$CONF/pubkey"
  ok "Keypair baru dibuat"
else
  ok "Key yang sudah ada dipertahankan"
fi
chown slowdns:slowdns "$CONF/privkey"; chmod 600 "$CONF/privkey"
[ -f "$CONF/pubkey" ] && chmod 644 "$CONF/pubkey" || true
printf '%s\n' "$DOMAIN" > "$CONF/domain"
printf '%s\n' "$XRAY_DOMAIN" > "$CONF/xray-domain"
printf '%s\n' "$NS_NAME" > "$CONF/ns-name"
printf '%s\n' "$DNSTT_DOMAIN" > "$CONF/dnstt-domain"
printf '%s\n' "$DNSTT_FORWARD" > "$CONF/dnstt-forward"
printf '%s\n' "$HC_DOMAIN" > "$CONF/hc-domain"
printf '%s\n' "$HC_FORWARD" > "$CONF/hc-forward"
printf '%s\n' "$SURYA_DOMAIN" > "$CONF/surya-domain"
printf '%s\n' "$SURYA_FORWARD" > "$CONF/surya-forward"

# Alamat dengar: IP utama VPS, supaya tidak bentrok dengan
# systemd-resolved yang memegang 127.0.0.53:53.
BIND_IP="${SLOWDNS_BIND_IP:-}"
[ -z "$BIND_IP" ] && BIND_IP="$(ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="src") print $(i+1)}' | head -n1)"
[ -z "$BIND_IP" ] && BIND_IP="0.0.0.0"

ARGS="-ns-name $NS_NAME -udp $BIND_IP:53 -mtu 1232 -privkey-file $CONF/privkey"
ARGS="$ARGS -xray-domain $XRAY_DOMAIN -xray-route $XRAY_ROUTE"
[ -n "$DNSTT_DOMAIN" ] && [ -n "$DNSTT_FORWARD" ] && \
  ARGS="$ARGS -dnstt-domain $DNSTT_DOMAIN -dnstt-forward $DNSTT_FORWARD"
if [ -n "$HC_DOMAIN" ]; then
  ARGS="$ARGS -hc-domain $HC_DOMAIN"
  [ -n "$HC_FORWARD" ] && ARGS="$ARGS -hc-forward $HC_FORWARD"
fi
[ -n "$SURYA_DOMAIN" ] && [ -n "$SURYA_FORWARD" ] && \
  ARGS="$ARGS -dnstt-domain $SURYA_DOMAIN -dnstt-forward $SURYA_FORWARD"

cat > "$UNIT" <<EOF
[Unit]
Description=SlowDNS R18 (satu binary, UDP 53)
After=network-online.target
Wants=network-online.target

[Service]
User=slowdns
AmbientCapabilities=CAP_NET_BIND_SERVICE
ExecStart=$BIN $ARGS $DOMAIN $UPSTREAM
Restart=always
RestartSec=3
LimitNOFILE=65535

[Install]
WantedBy=multi-user.target
EOF
ok "Layanan slowdns ditulis (dengar $BIND_IP:53)"

langkah 6 "Membersihkan susunan lama dan aturan UDP"
# Layanan lama FT/R18/demux dimatikan; binary lamanya dibiarkan
# di disk sebagai jalan mundur, tidak dijalankan.
for u in slowdns-r18 slowdns-r18-demux "$UNIT_LAMA"; do
  systemctl disable --now "$u" >/dev/null 2>&1 || true
done
rm -f "/etc/systemd/system/$UNIT_LAMA.service" "$BIN_LAMA"
rm -rf "/etc/systemd/system/$UNIT_LAMA.service.d" "$CONF_LAMA"
# Redirect lama 53 -> 5300/5301/5353 dibuang.
for p in 5300 5301 5353; do
  while iptables -t nat -C PREROUTING -p udp --dport 53 -j REDIRECT --to-ports "$p" 2>/dev/null; do
    iptables -t nat -D PREROUTING -p udp --dport 53 -j REDIRECT --to-ports "$p"
  done
done
# Pengecualian port 53 di paling atas, supaya DNAT udp-custom
# tidak menelan query SlowDNS.
iptables -t nat -C PREROUTING -p udp --dport 53 -j RETURN 2>/dev/null \
  || iptables -t nat -I PREROUTING 1 -p udp --dport 53 -j RETURN
iptables -C INPUT -p udp --dport 53 -j ACCEPT 2>/dev/null \
  || iptables -I INPUT 1 -p udp --dport 53 -j ACCEPT
mkdir -p /etc/iptables
iptables-save > /etc/iptables/rules.v4 2>/dev/null || true
ok "UDP 53 bebas dari DNAT udp-custom, redirect lama dibuang"

langkah 7 "Menyalakan dan memeriksa layanan"
systemctl daemon-reload
systemctl enable slowdns >/dev/null 2>&1
systemctl restart slowdns
sleep 2
if [ "$(systemctl is-active slowdns 2>/dev/null)" = "active" ]; then
  ok "Layanan aktif"
else
  journalctl -u slowdns -n 20 --no-pager >&2 || true
  gagal "Layanan tidak aktif. Lihat log di atas, cadangan di $BK"
fi
echo
keterangan
printf '%s✓ Selesai.%s Cadangan susunan lama: %s\n' "$HIJAU" "$MATI" "$BK"
