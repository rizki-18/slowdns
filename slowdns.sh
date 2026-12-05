#!/bin/bash
# Modul 20: Setup SlowDNS (DNSTT sc-fast22)
#
# Server SlowDNS (dnstt + patch sc-fast22) yang TERBUKA untuk
# semua aplikasi client DNSTT: 1FTunnel, HTTP Custom, NPV Tunnel,
# dan aplikasi sejenis. Tidak ada kunci aplikasi - server selalu
# menerima semua aplikasi yang mendukung SlowDNS/DNSTT.
# Jalur upstream SSH dipilih saat pemasangan:
#   [1] Dropbear (127.0.0.1:109)
#   [2] OpenSSH  (127.0.0.1:22)
# Basis: dnstt oleh bamsoftware, build oleh 1FORCR.

# --- PENGATURAN WARNA ---
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

REPO_RAW="${REPO_RAW:-https://raw.githubusercontent.com/rizki-18/slowdns/main}"
CONF_DIR="/etc/slowdns"
DOMAIN_FILE="$CONF_DIR/domain"
BIN_PATH="/usr/local/bin/slowdns"
UNIT_PATH="/etc/systemd/system/slowdns.service"
NAMA_SERVICE="slowdns"
PORT_DNSTT="5300"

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

baca_domain() {
    # Baca domain NS dari file /etc/slowdns/domain. Hasil: $CFG_NS
    CFG_NS=""
    if [ -f "$DOMAIN_FILE" ]; then
        CFG_NS=$(head -n 1 "$DOMAIN_FILE" 2>/dev/null | tr -d ' \t\r\n')
    fi
}

upstream_dari_unit() {
    # Ambil alamat upstream dari baris ExecStart unit (kata terakhir).
    if [ -f "$UNIT_PATH" ]; then
        grep '^ExecStart=' "$UNIT_PATH" 2>/dev/null | head -n 1 | awk '{print $NF}'
    fi
}

nama_jalur() {
    case "$1" in
        127.0.0.1:109) echo "Dropbear (127.0.0.1:109)" ;;
        127.0.0.1:22)  echo "OpenSSH (127.0.0.1:22)" ;;
        *)             echo "$1" ;;
    esac
}

# ---------- subcommand: status ----------

perintah_status() {
    echo "=================================================="
    echo "          STATUS SLOWDNS"
    echo "=================================================="
    baca_domain
    if [ ! -f "$CONF_DIR/server.pub" ]; then
        echo -e "${YELLOW}[!] SlowDNS belum terpasang di server ini.${NC}"
        echo "    Jalankan installer tanpa argumen untuk memasang."
        exit 0
    fi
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
    echo "Domain NS  : ${CFG_NS:-<tidak tercatat>}"
    echo "Public Key : $(cat "$CONF_DIR/server.pub")"
    local up
    up=$(upstream_dari_unit)
    echo "Upstream   : $(nama_jalur "${up:-<tidak tercatat>}")"
    echo "Mode       : Terbuka (semua aplikasi)"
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
        baca_domain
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

# ---------- installer utama ----------

pasang() {
    cek_root
    echo "=================================================="
    echo "   SETUP SLOWDNS (DNSTT) - SEMUA APLIKASI"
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

    echo "[2] Mengunduh binary server dari repo slowdns..."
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
    baca_domain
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

    echo "[7] Memilih jalur upstream SSH..."
    local upstream="${UPSTREAM:-}" jalur=""
    if [ -z "$upstream" ]; then
        echo "    Pilih jalur upstream SSH:"
        echo "    [1] Dropbear (port 109)"
        echo "    [2] OpenSSH (port 22)"
        tanya "    Pilih jalur [1/2, Enter = 1]: "
        case "$JAWABAN" in
            2) upstream="127.0.0.1:22" ;;
            1|"") upstream="127.0.0.1:109" ;;
            *)
                echo -e "${RED}[X] Pilihan jalur tidak valid!${NC}"
                exit 1
                ;;
        esac
    fi
    jalur=$(nama_jalur "$upstream")
    echo -e "${GREEN}    Jalur: $jalur${NC}"

    echo "[8] Menyimpan domain dan menyiapkan kunci server (keypair)..."
    cat > "$DOMAIN_FILE" <<EOF
$ns_domain
EOF
    chmod 644 "$DOMAIN_FILE"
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
    cat > "$UNIT_PATH" <<EOF
[Unit]
Description=SlowDNS server (dnstt sc-fast22) - terbuka untuk semua aplikasi
After=network-online.target
Wants=network-online.target

[Service]
User=$NAMA_SERVICE
ExecStart=$BIN_PATH -udp :$PORT_DNSTT -privkey-file $CONF_DIR/server.key -mtu 1232 -record-queue 2048 $ns_domain $upstream
Environment=SLOWDNS_KCP_WINDOW=3072
Environment=SLOWDNS_KCP_INTERVAL=10
Environment=SLOWDNS_KCP_ACK_NODELAY=1
Environment=GOGC=300
ExecStartPost=+/bin/sh -c 'iptables -t nat -C PREROUTING -p udp --dport 53 -j REDIRECT --to-ports $PORT_DNSTT 2>/dev/null || iptables -t nat -I PREROUTING -p udp --dport 53 -j REDIRECT --to-ports $PORT_DNSTT'
ExecStopPost=+/bin/sh -c 'iptables -t nat -D PREROUTING -p udp --dport 53 -j REDIRECT --to-ports $PORT_DNSTT 2>/dev/null || true'
Restart=always
RestartSec=3
LimitNOFILE=65535

[Install]
WantedBy=multi-user.target
EOF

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
    echo "Jalur      : $jalur (UDP $PORT_DNSTT <- 53)"
    echo "Mode       : Terbuka (semua aplikasi)"
    echo "=================================================="
    echo "Jangan lupa:"
    echo " - Record DNS: A <domain-host> -> IP VPS, NS $ns_domain"
    echo "   -> <domain-host>, Cloudflare DNS only (awan abu-abu)."
    echo " - UDP 53 harus terbuka di firewall penyedia VPS."
    echo " - Cek delegasi : bash slowdns.sh cek-delegasi"
    echo " - Lihat status : bash slowdns.sh status"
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
    ""|pasang|install)
        pasang "$2"
        ;;
    *)
        # Argumen lain dianggap domain NS untuk pemasangan
        pasang "$1"
        ;;
esac
