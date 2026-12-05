#!/bin/bash
# ==================================================
# SlowDNS Multi - Server SlowDNS untuk Semua Aplikasi
# Satu binary server (dnstt + patch sc-fast22) dengan
# dua mode: Terbuka (semua aplikasi) dan Khusus
# 1FTunnel (SLOWDNS_APP_LOCK=on).
# Basis: dnstt oleh bamsoftware, build oleh 1FORCR.
# ==================================================

GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
NC='\033[0m'

REPO_RAW="${REPO_RAW:-https://raw.githubusercontent.com/rizki-18/slowdns-multi/main}"
CONF_DIR="/etc/slowdns-multi"
CONF_FILE="$CONF_DIR/install.conf"
BIN_PATH="/usr/local/bin/slowdns-multi"
UNIT_PATH="/etc/systemd/system/slowdns-multi.service"
NAMA_SERVICE="slowdns-multi"
PORT_DNSTT="5300"
UPSTREAM="127.0.0.1:109"

# ---------- fungsi bantu ----------

tanya() {
    # Hasil jawaban disimpan di $JAWABAN. Baca dari /dev/tty supaya
    # tetap bisa bertanya walau script dijalankan lewat curl | bash.
    if [ -e /dev/tty ]; then
        read -r -p "$1" JAWABAN < /dev/tty || JAWABAN=""
    else
        read -r -p "$1" JAWABAN || JAWABAN=""
    fi
}

cek_root() {
    if [ "$(id -u)" != "0" ]; then
        echo -e "${RED}[!] Jalankan sebagai root (sudo).${NC}"
        exit 1
    fi
}

baca_config() {
    # Baca nilai dari install.conf tanpa mengeksekusinya. Hasil: $CFG_NS, $CFG_LOCK
    CFG_NS=""
    CFG_LOCK="off"
    if [ -f "$CONF_FILE" ]; then
        CFG_NS=$(grep '^NS_DOMAIN=' "$CONF_FILE" 2>/dev/null | head -n 1 | cut -d= -f2-)
        CFG_LOCK=$(grep '^APP_LOCK=' "$CONF_FILE" 2>/dev/null | head -n 1 | cut -d= -f2-)
        [ -z "$CFG_LOCK" ] && CFG_LOCK="off"
    fi
}

simpan_config() {
    mkdir -p "$CONF_DIR"
    cat > "$CONF_FILE" <<EOF
NS_DOMAIN=$1
APP_LOCK=$2
PORT=$PORT_DNSTT
UPSTREAM=$UPSTREAM
EOF
    chmod 644 "$CONF_FILE"
}

mode_dari_unit() {
    # Cetak "on" bila unit memasang SLOWDNS_APP_LOCK=on, selain itu "off"
    if [ -f "$UNIT_PATH" ] && grep -q '^Environment=SLOWDNS_APP_LOCK=on' "$UNIT_PATH"; then
        echo "on"
    else
        echo "off"
    fi
}

teks_mode() {
    if [ "$1" = "on" ]; then
        echo "Khusus 1FTunnel (APP_LOCK on)"
    else
        echo "Terbuka - semua aplikasi (APP_LOCK off)"
    fi
}

# ---------- subcommand: status ----------

perintah_status() {
    echo "=================================================="
    echo "          STATUS SLOWDNS MULTI"
    echo "=================================================="
    baca_config
    if [ ! -f "$CONF_DIR/server.pub" ]; then
        echo -e "${YELLOW}[!] SlowDNS Multi belum terpasang di server ini.${NC}"
        echo "    Jalankan installer tanpa argumen untuk memasang."
        exit 0
    fi
    echo "Domain NS  : ${CFG_NS:-<tidak tercatat>}"
    echo "Public Key : $(cat "$CONF_DIR/server.pub")"
    echo "Mode Kunci : $(teks_mode "$(mode_dari_unit)")"
    echo "Listen     : UDP $PORT_DNSTT -> $UPSTREAM (Dropbear)"
    if command -v systemctl >/dev/null 2>&1; then
        echo "Service    : $(systemctl is-active $NAMA_SERVICE 2>/dev/null) / $(systemctl is-enabled $NAMA_SERVICE 2>/dev/null)"
    fi
    if command -v ss >/dev/null 2>&1; then
        if ss -uln 2>/dev/null | grep -q ":$PORT_DNSTT "; then
            echo "Port UDP   : $PORT_DNSTT sedang listen"
        else
            echo -e "${YELLOW}Port UDP   : $PORT_DNSTT BELUM listen${NC}"
        fi
    fi
    echo "=================================================="
}

# ---------- subcommand: cek-delegasi ----------

dig_tanya() {
    # $1 = server tujuan ("@x" atau kosong), sisa argumen diteruskan ke dig.
    # Hasil mentah disimpan di $DIG_OUT. Coba UDP dulu, lalu TCP.
    local server="$1"; shift
    DIG_OUT=$(dig $server "$@" +time=5 +tries=2 2>/dev/null)
    if [ -z "$DIG_OUT" ]; then
        DIG_OUT=$(dig +tcp $server "$@" +time=5 +tries=2 2>/dev/null)
    fi
}

perintah_cek_delegasi() {
    local domain="$1"
    if ! command -v dig >/dev/null 2>&1; then
        echo -e "${RED}[!] Perintah dig tidak ditemukan. Pasang dulu: apt install -y dnsutils${NC}"
        exit 1
    fi
    if [ -z "$domain" ]; then
        baca_config
        domain="$CFG_NS"
    fi
    if [ -z "$domain" ]; then
        tanya "Masukkan domain NS yang mau dicek: "
        domain="$JAWABAN"
    fi
    if [ -z "$domain" ]; then
        echo -e "${RED}[!] Domain NS kosong.${NC}"
        exit 1
    fi

    echo "=================================================="
    echo "          CEK DELEGASI NS"
    echo "=================================================="
    echo "Domain NS : $domain"

    # Zona induk = domain tanpa label pertama (slowdns.contoh.com -> contoh.com)
    local induk
    induk=$(echo "$domain" | cut -d. -f2-)

    # Nameserver otoritatif zona induk
    dig_tanya "" +short NS "$induk"
    local daftar_auth auth
    daftar_auth=$(echo "$DIG_OUT" | grep -E '^[A-Za-z0-9.-]+\.$' | head -n 3)
    if [ -z "$daftar_auth" ]; then
        echo -e "${RED}[X] Nameserver otoritatif untuk $induk tidak ditemukan.${NC}"
        echo "    Pastikan domain induk aktif dan sudah punya nameserver."
        exit 1
    fi
    auth=$(echo "$daftar_auth" | head -n 1)
    echo "Otoritatif: $auth (zona induk $induk)"
    echo ""
    echo "[1] Bertanya langsung ke nameserver otoritatif..."
    echo "    (Hasil kosong lewat resolver biasa itu NORMAL untuk"
    echo "     delegasi DNSTT, jadi cek ini tidak lewat resolver.)"

    dig_tanya "@$auth" NS "$domain" +norecurse
    local target
    target=$(echo "$DIG_OUT" | grep -Ei "^${domain}\.?[[:space:]]+[0-9]+[[:space:]]+IN[[:space:]]+NS[[:space:]]+" | awk '{print $NF}' | sed 's/\.$//' | head -n 1)

    if [ -z "$target" ]; then
        echo -e "${RED}[X] Delegasi NS untuk $domain BELUM ditemukan di otoritatif.${NC}"
        echo ""
        echo "    Yang harus dibuat di pengelola DNS domain induk:"
        echo "      A   <domain-host>  ->  IP VPS ini"
        echo "      NS  $domain  ->  <domain-host>"
        echo "    Di Cloudflare kedua record harus DNS only (awan abu-abu)."
        echo "    Tunggu beberapa menit setelah membuat record, lalu cek lagi."
        exit 1
    fi

    echo -e "${GREEN}[OK] Delegasi ditemukan: $domain NS -> $target${NC}"
    echo ""
    echo "[2] Memeriksa record A untuk $target..."
    dig_tanya "" +short A "$target"
    local daftar_ip
    daftar_ip=$(echo "$DIG_OUT" | grep -E '^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$')
    if [ -n "$daftar_ip" ]; then
        echo -e "${GREEN}[OK] $target mengarah ke: $(echo "$daftar_ip" | tr '\n' ' ')${NC}"
        echo "     Pastikan salah satunya adalah IP VPS ini."
    else
        echo -e "${YELLOW}[!] Record A untuk $target belum terbaca.${NC}"
        echo "    Delegasi sudah benar, tapi domain tujuannya belum punya"
        echo "    record A ke IP VPS. Buat record A-nya lalu tunggu propagasi."
        exit 1
    fi
    echo "=================================================="
    echo -e "${GREEN}Delegasi NS sehat. Server siap menerima koneksi SlowDNS.${NC}"
}

# ---------- subcommand: ganti mode ----------

perintah_ganti_mode() {
    # $1 = on (kunci, khusus 1FTunnel) / off (terbuka, semua aplikasi)
    local target_mode="$1"
    cek_root
    if [ ! -f "$UNIT_PATH" ]; then
        echo -e "${RED}[!] Unit $NAMA_SERVICE belum terpasang. Jalankan installer dulu.${NC}"
        exit 1
    fi
    local mode_sekarang
    mode_sekarang=$(mode_dari_unit)
    if [ "$mode_sekarang" = "$target_mode" ]; then
        echo -e "${YELLOW}[!] Mode saat ini sudah: $(teks_mode "$target_mode")${NC}"
        exit 0
    fi
    if [ "$target_mode" = "on" ]; then
        sed -i '/^Environment=GOGC=300/a Environment=SLOWDNS_APP_LOCK=on' "$UNIT_PATH"
    else
        sed -i '/^Environment=SLOWDNS_APP_LOCK=on/d' "$UNIT_PATH"
    fi
    baca_config
    [ -n "$CFG_NS" ] && simpan_config "$CFG_NS" "$target_mode"
    systemctl daemon-reload
    systemctl restart "$NAMA_SERVICE"
    sleep 2
    if systemctl is-active --quiet "$NAMA_SERVICE"; then
        echo -e "${GREEN}[OK] Mode diganti: $(teks_mode "$target_mode")${NC}"
        if [ "$target_mode" = "on" ]; then
            echo "    Log akan menampilkan: app lock on: only the 1FTunnel client is accepted"
        fi
    else
        echo -e "${RED}[X] Service gagal jalan setelah ganti mode. Cek: journalctl -u $NAMA_SERVICE -n 30${NC}"
        exit 1
    fi
}

# ---------- installer utama ----------

pasang() {
    cek_root
    echo "=================================================="
    echo "   SLOWDNS MULTI - SERVER SLOWDNS SEMUA APLIKASI"
    echo "=================================================="
    echo ""

    echo "[1] Mendeteksi arsitektur server..."
    local arch file_binary
    arch=$(uname -m)
    case "$arch" in
        x86_64|amd64)  file_binary="slowdns-server-linux-amd64" ;;
        aarch64|arm64) file_binary="slowdns-server-linux-arm64" ;;
        *)
            echo -e "${RED}[X] Arsitektur tidak didukung: $arch${NC}"
            exit 1
            ;;
    esac
    echo -e "${GREEN}    Arsitektur: $arch -> $file_binary${NC}"

    if ! command -v curl >/dev/null 2>&1; then
        echo "[..] curl belum ada, memasang curl dulu..."
        apt-get update -qq && apt-get install -y -qq curl ca-certificates >/dev/null 2>&1
    fi

    echo "[2] Mengunduh binary server dari repo slowdns-multi..."
    local tmpdir
    tmpdir=$(mktemp -d)
    if ! curl -fsSL -o "$tmpdir/$file_binary" "$REPO_RAW/$file_binary" || \
       ! curl -fsSL -o "$tmpdir/SHA256SUMS" "$REPO_RAW/SHA256SUMS"; then
        echo -e "${RED}[X] Gagal mengunduh dari $REPO_RAW${NC}"
        rm -rf "$tmpdir"
        exit 1
    fi

    echo "[3] Memverifikasi SHA256 binary..."
    if ! (cd "$tmpdir" && grep " $file_binary\$" SHA256SUMS | sha256sum -c - >/dev/null 2>&1); then
        echo -e "${RED}[X] SHA256 TIDAK COCOK. Pemasangan dibatalkan.${NC}"
        rm -rf "$tmpdir"
        exit 1
    fi
    echo -e "${GREEN}    SHA256 cocok, binary asli.${NC}"

    echo "[4] Memasang binary ke $BIN_PATH..."
    install -m 755 "$tmpdir/$file_binary" "$BIN_PATH"
    rm -rf "$tmpdir"

    echo "[5] Menyiapkan user sistem dan folder config..."
    if ! id -u "$NAMA_SERVICE" >/dev/null 2>&1; then
        useradd --system --no-create-home --shell /usr/sbin/nologin "$NAMA_SERVICE"
    fi
    mkdir -p "$CONF_DIR"
    chmod 755 "$CONF_DIR"

    echo "[6] Menentukan domain NS..."
    local ns_domain="${NS_DOMAIN:-}"
    if [ -z "$ns_domain" ] && [ -n "$1" ]; then
        ns_domain="$1"
    fi
    baca_config
    if [ -z "$ns_domain" ] && [ -n "$CFG_NS" ]; then
        ns_domain="$CFG_NS"
        echo "    Memakai domain NS tersimpan: $ns_domain"
    fi
    while [ -z "$ns_domain" ]; do
        tanya "    Masukkan domain NS (contoh: slowdns.domainkamu.com): "
        ns_domain="$JAWABAN"
    done
    if ! echo "$ns_domain" | grep -Eq '^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?(\.[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?)+$'; then
        echo -e "${RED}[X] Format domain NS tidak valid: $ns_domain${NC}"
        exit 1
    fi
    echo -e "${GREEN}    Domain NS: $ns_domain${NC}"

    echo "[7] Memilih mode kunci aplikasi..."
    local app_lock="${APP_LOCK:-}"
    if [ -z "$app_lock" ]; then
        echo "    [1] Terbuka - semua aplikasi (1FTunnel, HTTP Custom,"
        echo "                  NPV Tunnel, dan aplikasi DNSTT lain)"
        echo "    [2] Khusus 1FTunnel - aplikasi lain ditolak"
        tanya "    Pilih mode [1/2, Enter = 1]: "
        case "$JAWABAN" in
            2) app_lock="on" ;;
            *) app_lock="off" ;;
        esac
    fi
    echo -e "${GREEN}    Mode: $(teks_mode "$app_lock")${NC}"

    echo "[8] Menyiapkan kunci server (keypair)..."
    if [ -f "$CONF_DIR/server.key" ]; then
        echo "    server.key lama dipakai lagi (pubkey tidak berubah)."
    else
        "$BIN_PATH" -gen-key -privkey-file "$CONF_DIR/server.key" -pubkey-file "$CONF_DIR/server.pub"
        echo "    Keypair baru dibuat. CADANGKAN server.key baik-baik:"
        echo "    bila hilang, pubkey berubah dan semua config client"
        echo "    harus diperbarui."
    fi
    chown "$NAMA_SERVICE:$NAMA_SERVICE" "$CONF_DIR/server.key"
    chmod 600 "$CONF_DIR/server.key"
    chmod 644 "$CONF_DIR/server.pub"

    echo "[9] Menulis unit systemd $NAMA_SERVICE..."
    local baris_lock=""
    if [ "$app_lock" = "on" ]; then
        baris_lock="Environment=SLOWDNS_APP_LOCK=on"
    fi
    cat > "$UNIT_PATH" <<EOF
[Unit]
Description=SlowDNS Multi - server SlowDNS semua aplikasi (dnstt)
After=network-online.target
Wants=network-online.target

[Service]
User=$NAMA_SERVICE
ExecStart=$BIN_PATH -udp :$PORT_DNSTT -privkey-file $CONF_DIR/server.key -mtu 1232 -record-queue 2048 $ns_domain $UPSTREAM
Environment=SLOWDNS_KCP_WINDOW=3072
Environment=SLOWDNS_KCP_INTERVAL=10
Environment=SLOWDNS_KCP_ACK_NODELAY=1
Environment=GOGC=300
$baris_lock
ExecStartPost=+/bin/sh -c 'iptables -t nat -C PREROUTING -p udp --dport 53 -j REDIRECT --to-ports $PORT_DNSTT 2>/dev/null || iptables -t nat -I PREROUTING -p udp --dport 53 -j REDIRECT --to-ports $PORT_DNSTT'
ExecStopPost=+/bin/sh -c 'iptables -t nat -D PREROUTING -p udp --dport 53 -j REDIRECT --to-ports $PORT_DNSTT 2>/dev/null || true'
Restart=always
RestartSec=3
LimitNOFILE=65535

[Install]
WantedBy=multi-user.target
EOF
    # Baris Environment kosong (mode terbuka) dibersihkan supaya unit rapi
    sed -i '/^$/N;/^\n$/D' "$UNIT_PATH"
    simpan_config "$ns_domain" "$app_lock"

    echo "[10] Menjalankan service..."
    systemctl daemon-reload
    systemctl enable --now "$NAMA_SERVICE" >/dev/null 2>&1
    sleep 2

    echo ""
    echo "=================================================="
    if systemctl is-active --quiet "$NAMA_SERVICE"; then
        echo -e "${GREEN}   PEMASANGAN BERHASIL${NC}"
    else
        echo -e "${RED}   SERVICE BELUM JALAN${NC}"
        echo "   Cek log: journalctl -u $NAMA_SERVICE -n 30 --no-pager"
    fi
    echo "=================================================="
    echo "Domain NS  : $ns_domain"
    echo "Public Key : $(cat "$CONF_DIR/server.pub")"
    echo "Mode       : $(teks_mode "$app_lock")"
    echo "Upstream   : Dropbear $UPSTREAM (UDP $PORT_DNSTT <- 53)"
    echo "=================================================="
    echo "Jangan lupa:"
    echo " - Record DNS: A <domain-host> -> IP VPS, NS $ns_domain"
    echo "   -> <domain-host>, Cloudflare DNS only (awan abu-abu)."
    echo " - UDP 53 harus terbuka di firewall penyedia VPS."
    echo " - Cek delegasi : bash slowdns-multi.sh cek-delegasi"
    echo " - Lihat status : bash slowdns-multi.sh status"
    echo " - Ganti mode   : bash slowdns-multi.sh mode-terbuka / mode-kunci"
    echo "=================================================="
}

# ---------- penyalur perintah ----------

case "$1" in
    status)
        perintah_status
        ;;
    cek-delegasi)
        perintah_cek_delegasi "$2"
        ;;
    mode-terbuka)
        perintah_ganti_mode "off"
        ;;
    mode-kunci)
        perintah_ganti_mode "on"
        ;;
    ""|pasang|install)
        pasang "$2"
        ;;
    *)
        # Argumen lain dianggap domain NS untuk pemasangan
        pasang "$1"
        ;;
esac
