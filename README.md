# SlowDNS Multi

Server SlowDNS (dnstt) untuk **semua aplikasi**: 1FTunnel, HTTP Custom,
NPV Tunnel, dan client DNSTT lain — dari **satu binary server yang sama**.

Rahasianya ada di saklar `SLOWDNS_APP_LOCK` milik build sc-fast22:

- **Mode Terbuka** (kunci mati): semua aplikasi bisa tersambung.
- **Mode Khusus 1FTunnel** (kunci menyala): hanya 1FTunnel 0.7.22+.

Satu domain NS, satu pubkey, bisa diganti mode kapan saja tanpa
install ulang dan tanpa mengubah config client.

## Isi repo

| File | Isi |
|---|---|
| `slowdns-multi.sh` | Installer + perintah status / cek-delegasi / ganti mode |
| `slowdns-server-linux-amd64` | Binary server VPS x86-64 |
| `slowdns-server-linux-arm64` | Binary server VPS ARM |
| `SHA256SUMS` | Cek keaslian binary |
| `PANDUAN.md` | Panduan lengkap: record DNS, instalasi, setting per aplikasi, troubleshooting |
| `NOTICE.txt` | Kredit: dnstt oleh bamsoftware, build sc-fast22 oleh 1FORCR |

## Cara pakai

Satu perintah (sebagai root):

```bash
curl -fsSL https://raw.githubusercontent.com/rizki-18/slowdns-multi/main/slowdns-multi.sh | bash
```

Atau clone dulu lalu jalankan:

```bash
git clone https://github.com/rizki-18/slowdns-multi.git
cd slowdns-multi
bash slowdns-multi.sh
```

Domain NS juga bisa diisi duluan supaya tidak ditanya:

```bash
NS_DOMAIN=slowdns.domainkamu.com bash slowdns-multi.sh
```

Setelah terpasang:

```bash
bash slowdns-multi.sh status         # NS, pubkey, mode, status service
bash slowdns-multi.sh cek-delegasi   # cek delegasi NS ke otoritatif
bash slowdns-multi.sh mode-terbuka   # semua aplikasi
bash slowdns-multi.sh mode-kunci     # khusus 1FTunnel
```

Sebelum memasang, siapkan dulu record DNS-nya — caranya ada di
[PANDUAN.md](PANDUAN.md). Di sana juga ada panduan setting untuk tiap
aplikasi dan langkah cek bila ada aplikasi yang gagal terhubung
(penyebabnya hampir selalu config client atau jalur DNS jaringan,
misalnya WiFi — bukan servernya).
