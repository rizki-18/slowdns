# SlowDNS

Server SlowDNS (dnstt) yang **terbuka untuk semua aplikasi**:
1FTunnel, HTTP Custom, NPV Tunnel, dan client DNSTT lain — dari
**satu binary server yang sama**, tanpa kunci aplikasi.

Jalur upstream SSH dipilih saat pemasangan: **Dropbear**
(`127.0.0.1:109`) atau **OpenSSH** (`127.0.0.1:22`). Satu domain NS,
satu pubkey, untuk semua aplikasi.

## Isi repo

| File | Isi |
|---|---|
| `slowdns.sh` | Installer + perintah status / cek-delegasi |
| `slowdns-server-linux-amd64` | Binary server VPS x86-64 |
| `slowdns-server-linux-arm64` | Binary server VPS ARM |
| `SHA256SUMS` | Cek keaslian file |
| `PANDUAN.md` | Panduan lengkap: record DNS, instalasi, setting per aplikasi, troubleshooting |
| `NOTICE.txt` | Kredit: dnstt oleh bamsoftware, build sc-fast22 oleh 1FORCR |

## Cara pakai

Satu perintah (sebagai root):

```bash
curl -fsSL https://raw.githubusercontent.com/rizki-18/slowdns/main/slowdns.sh | bash
```

Atau clone dulu lalu jalankan:

```bash
git clone https://github.com/rizki-18/slowdns.git
cd slowdns
bash slowdns.sh
```

Domain NS juga bisa diisi duluan supaya tidak ditanya:

```bash
NS_DOMAIN=slowdns.domainkamu.com bash slowdns.sh
```

Setelah terpasang:

```bash
bash slowdns.sh status         # NS, pubkey, jalur, status service
bash slowdns.sh cek-delegasi   # cek delegasi NS ke otoritatif
```

Sebelum memasang, siapkan dulu record DNS-nya — caranya ada di
[PANDUAN.md](PANDUAN.md). Di sana juga ada panduan setting untuk tiap
aplikasi dan langkah cek bila ada aplikasi yang gagal terhubung
(penyebabnya hampir selalu config client atau jalur DNS jaringan,
misalnya WiFi — bukan servernya). Catatan lapangan: server ini terbuka
untuk semua aplikasi, tetapi khusus jalur **opok** (nol pulsa nol
kuota), client yang saat ini matang adalah **1FTunnel** dan
**HTTP Custom versi baru**; aplikasi lain bisa tersambung, hanya
belum semuanya stabil di jalur opok.
