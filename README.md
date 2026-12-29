# SlowDNS R18

Satu binary SlowDNS untuk ekosistem Rizki18_Project. Sejak v4.7
susunan lama FT + R18 + demux (tiga proses) diganti satu binary
dan satu layanan yang dengar di UDP 53. Paket dipilah dari suffix
nameserver, suffix terpanjang yang cocok menang.

Jalur yang dilayani:

- **SSH** — 1FTunnel, R18VPN, dan aplikasi DNSTT umum, diteruskan
  ke Dropbear loopback.
- **Xray** — 1FTunnel Xray, dipilah dari path WebSocket
  `/vless`, `/vmess`, `/trojan`.
- **DeemXray** — diteruskan mentah ke inbound DNSTT Xray.
- **HTTP Custom / Surya** — slot forward mentah ke binary resmi
  loopback, karena aplikasi itu punya autentikasi identitas
  tambahan yang tidak direplikasi di sini.

Query yang diterima: SVCB, HTTPS, DNSKEY, TXT, NULL, A, AAAA, NS,
CNAME, MX, SRV. Query SVCB dan HTTPS penting di jaringan seluler
yang menyaring query TXT bernama panjang.

Key SlowDNS sekarang satu: 64 hex. Key FT lama dipertahankan saat
upgrade, jadi config pelanggan yang sudah tersebar tetap jalan.
Key R18 48 hex lama tidak didukung lagi, mesin R18 sudah dihapus
dari server dan aplikasi, hanya dnstt.

Berbasis dnstt karya David Fifield (CC0, lihat `src/COPYING`) yang
dikembangkan lebih lanjut untuk kebutuhan R18: pemilah
multi-domain, cache query duplikat, jawaban poll cepat, dan ukuran
respons adaptif yang aman untuk jaringan seluler. Sumber lengkap
ada di folder `src/`, binary rilis dibangun dari sumber itu untuk
amd64 dan arm64.

## Pasang

    bash slowdns.sh install

Installer berwarna dan bernomor langkah: memeriksa arsitektur,
menentukan nameserver, mengambil binary dan memeriksa SHA-256,
mencadangkan susunan lama, memasang binary dan key, membersihkan
layanan lama dan aturan UDP, lalu menyalakan dan memeriksa
layanan. Banner sukses hanya tampil bila layanan benar-benar
aktif.

Non-interaktif:

    SLOWDNS_DOMAIN=ns.contoh.id \
    SLOWDNS_XRAY_DOMAIN=ns-xray.contoh.id \
    SLOWDNS_NS_NAME=ssh.contoh.id \
    bash slowdns.sh install

Variabel lain: `SLOWDNS_UPSTREAM`, `SLOWDNS_XRAY_ROUTE`,
`SLOWDNS_DNSTT_DOMAIN` + `SLOWDNS_DNSTT_FORWARD`,
`SLOWDNS_HC_DOMAIN` + `SLOWDNS_HC_FORWARD`,
`SLOWDNS_SURYA_DOMAIN` + `SLOWDNS_SURYA_FORWARD`,
`SLOWDNS_LOCAL_DIR` untuk ambil binary dari folder lokal.

Record DNS yang harus dibuat di Cloudflare: NS jalur SSH dan NS
jalur Xray (dan NS opsional lain) menunjuk ke host VPS.

## Perintah lain

    bash slowdns.sh status      keadaan, NS, dan key
    bash slowdns.sh uninstall   hapus layanan, key dicadangkan

## Build sendiri

    cd src
    CGO_ENABLED=0 GOOS=linux GOARCH=amd64 go build -trimpath -ldflags="-s -w" -o ../slowdns-linux-amd64 ./dnstt-server
    CGO_ENABLED=0 GOOS=linux GOARCH=arm64 go build -trimpath -ldflags="-s -w" -o ../slowdns-linux-arm64 ./dnstt-server

## Catatan

- Tidak ada update otomatis, tidak ada telemetri, tidak ada
  panggilan keluar selain upstream yang dikonfigurasi operator.
- Jawaban poll kosong dikirim langsung berisi satu record kosong
  sesuai qtype, supaya probe klien tidak timeout.
- Ukuran respons downstream mulai dari ukuran aman dan naik hanya
  bila ACK membuktikan respons sebelumnya sampai.
- Layanan jalan sebagai user khusus `slowdns`, bukan root.
- Lisensi: CC0 1.0, lihat `src/COPYING`.
