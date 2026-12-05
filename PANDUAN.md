# Panduan SlowDNS Multi

Server SlowDNS (dnstt) yang bisa dipakai **semua aplikasi** yang mendukung
SlowDNS/DNSTT: 1FTunnel, HTTP Custom, NPV Tunnel, dan aplikasi sejenis.

Paket ini memakai **satu binary server yang sama** untuk semua aplikasi
(dnstt `v1.20260501.0` + patch 1FORCR `sc-fast22`). Yang membedakan hanya
**mode kunci aplikasi**:

| Mode | Isi | Yang bisa tersambung |
|---|---|---|
| **Terbuka** (bawaan) | `SLOWDNS_APP_LOCK` mati | 1FTunnel semua versi **dan** semua client DNSTT standar |
| **Khusus 1FTunnel** | `SLOWDNS_APP_LOCK=on` | hanya 1FTunnel 0.7.22 ke atas |

Jadi tidak perlu dua server dan tidak perlu dua domain. Satu NS, satu
pubkey, untuk semua aplikasi — kecuali kamu memang ingin mengunci server
hanya untuk 1FTunnel.

## Isi paket

| File | Untuk |
|---|---|
| `slowdns-multi.sh` | Installer + perintah status, cek delegasi, dan ganti mode |
| `slowdns-server-linux-amd64` | Binary server untuk VPS x86-64 (`uname -m` = `x86_64`) |
| `slowdns-server-linux-arm64` | Binary server untuk VPS ARM (`uname -m` = `aarch64`) |
| `SHA256SUMS` | Cek keaslian binary |
| `PANDUAN.md` | Dokumen ini |
| `NOTICE.txt` | Kredit dan lisensi |

## Kebutuhan

- VPS Linux 64-bit (amd64 atau arm64) dengan systemd dan akses root.
- Dropbear jalan di `127.0.0.1:109` (upstream SSH paket ini).
- Sebuah domain yang record DNS-nya bisa kamu atur.
- Port **UDP 53 terbuka** di firewall VPS **dan** firewall penyedia
  (misalnya panel Lighthouse/Firewall di Tencent Cloud). Ini yang paling
  sering terlupa.
- Paket `dnsutils` (untuk perintah `dig` saat cek delegasi):
  `apt install -y dnsutils`

## 1. Buat record DNS dulu

Misalnya domain kamu `rizki18.cloud`, IP VPS `43.156.76.143`, dan domain
NS yang mau dipakai `slowdns.rizki18.cloud`:

| Tipe | Nama | Isi / Tujuan |
|---|---|---|
| A | `ssh-sg2.rizki18.cloud` (domain host) | `43.156.76.143` (IP VPS) |
| NS | `slowdns.rizki18.cloud` (domain NS) | `ssh-sg2.rizki18.cloud` (domain host di atas) |

Polanya selalu begitu:

- **Record A**: satu nama domain biasa yang menunjuk ke IP VPS.
- **Record NS**: subdomain yang akan jadi alamat SlowDNS, didelegasikan
  ke nama domain A tadi.

Di **Cloudflare**, kedua record harus **DNS only (awan abu-abu)**, jangan
proxied (awan oranye). Record NS yang proxied tidak akan bekerja untuk
delegasi seperti ini.

Tunggu beberapa menit setelah membuat record (propagasi), lalu lanjut.

## 2. Pasang server

```bash
bash slowdns-multi.sh
```

Installer akan:

1. Mendeteksi arsitektur (amd64/arm64).
2. Mengunduh binary dari repo ini dan **memverifikasi SHA256**-nya.
   Kalau tidak cocok, pemasangan berhenti.
3. Memasang binary ke `/usr/local/bin/slowdns-multi`.
4. Membuat user sistem `slowdns-multi` dan folder `/etc/slowdns-multi`.
5. Menanyakan **domain NS** (atau isi env `NS_DOMAIN` sebelumnya).
6. Menanyakan **mode**: `[1] Terbuka` atau `[2] Khusus 1FTunnel`.
7. Membuat keypair di `/etc/slowdns-multi/server.key` dan `server.pub`
   (hanya sekali; pemasangan ulang memakai kunci lama, jadi pubkey
   tidak berubah).
8. Menulis unit `slowdns-multi.service`: listen UDP **5300**, upstream
   Dropbear `127.0.0.1:109`, redirect NAT **UDP 53 → 5300** ditanam dari
   unit (menyala bersama service, hilang saat service berhenti).
9. Menjalankan service dan menampilkan **domain NS + public key**.

**Simpan cadangan `server.key`.** File itu rahasia. Kalau hilang atau
dibuat ulang, pubkey berubah dan semua config client harus diperbarui.
`server.pub` sebaliknya aman dibagikan — itu yang diisi ke aplikasi.

## 3. Cek delegasi NS

```bash
bash slowdns-multi.sh cek-delegasi
```

Perintah ini memeriksa delegasi **langsung ke nameserver otoritatif**
zona induk, bukan lewat resolver biasa.

Kenapa begitu? Untuk delegasi DNSTT, query `dig NS <domain-ns>` lewat
resolver rekursif (misalnya 8.8.8.8) bisa menghasilkan **jawaban kosong
dan itu NORMAL** — resolver tidak menyimpan delegasi seperti itu di
cache-nya. Jadi hasil kosong lewat resolver **bukan** bukti delegasi
rusak. Yang menentukan adalah jawaban nameserver otoritatif induknya,
dan itu yang dicek perintah ini, sekaligus record A domain tujuannya.

## 4. Ganti mode tanpa install ulang

```bash
bash slowdns-multi.sh mode-terbuka   # semua aplikasi bisa tersambung
bash slowdns-multi.sh mode-kunci     # hanya 1FTunnel 0.7.22+
bash slowdns-multi.sh status         # lihat NS, pubkey, mode, service
```

Ganti mode hanya mengubah baris `Environment=SLOWDNS_APP_LOCK=on` di
unit, lalu service direstart. Pubkey dan domain NS **tidak berubah**,
jadi config client yang sudah beredar tetap berlaku.

Pakai mode **Khusus 1FTunnel** hanya bila semua pemakai memang memakai
1FTunnel 0.7.22 ke atas. Selama mode itu menyala, aplikasi lain akan
ditolak dan di log muncul:

```text
app lock on: only the 1FTunnel client is accepted
```

## 5. Setting di aplikasi client

Kolom yang diisi **selalu sama** di semua aplikasi, hanya nama menunya
yang berbeda-beda:

| Isian | Nilai |
|---|---|
| **NS / Nameserver / Domain NS** | domain NS kamu (mis. `slowdns.rizki18.cloud`) |
| **Public key / Pubkey** | isi `/etc/slowdns-multi/server.pub` (64 karakter) |
| **Host / IP SSH** | domain host atau IP VPS |
| **Port SSH** | port Dropbear yang terbuka untuk client (di stack ini 109/143) |
| **Username + Password** | akun SSH seperti biasa |

Catatan per aplikasi:

- **1FTunnel** — buat config SSH, di Metode koneksi pilih **SlowDNS**,
  isi NS dan public key, Resolver biarkan otomatis, Tipe: Otomatis.
  Butuh 1FTunnel **0.7.22 atau lebih baru** bila mode kunci menyala;
  di mode Terbuka versi lama pun bisa.
- **HTTP Custom** — pilih mode **SlowDNS (DNSTT)** pada config, isi NS
  dan pubkey yang sama, lalu akun SSH seperti biasa.
- **NPV Tunnel** — pilih tipe **SlowDNS/DNSTT**, isi NS dan pubkey yang
  sama, lalu akun SSH seperti biasa.
- **Aplikasi DNSTT lain** — selama ada kolom NS + pubkey, isinya sama
  persis seperti di atas. Tidak ada pubkey khusus per aplikasi.

Satu akun SSH yang sama bisa dipakai di semua aplikasi di atas secara
bergantian, karena yang melayani memang satu server yang sama.

## 6. Kalau satu aplikasi gagal terhubung

Pengalaman selama ini: bila server sudah jalan dan satu aplikasi bisa
tersambung, kegagalan di aplikasi lain **hampir selalu** disebabkan
config client atau jalur DNS jaringannya — bukan servernya. Server yang
sama melayani semua aplikasi; ia tidak memilih-milih kecuali mode kunci
sedang menyala.

Langkah cek, berurutan:

1. **Samakan pubkey.** Salin ulang isi `server.pub` dari
   `bash slowdns-multi.sh status`, tempel ulang ke aplikasi. Salah satu
   karakter saja = gagal, dan di log server muncul
   `unexpected client payload`.
2. **Cek mode.** Kalau aplikasi yang gagal bukan 1FTunnel, pastikan
   mode **Terbuka**: `bash slowdns-multi.sh mode-terbuka`.
3. **Bandingkan jaringan.** Coba dari **data seluler** dan dari **WiFi**.
   Kalau data seluler bisa tapi WiFi tidak (atau sebaliknya), itu soal
   **jalur DNS jaringan tersebut**: resolver WiFi/ISP bisa menyaring,
   mengalihkan, atau membatasi query DNS keluar, dan query SlowDNS yang
   panjang sering jadi korban. Server tidak bisa menyembuhkan ini.
   Yang bisa dicoba di sisi client: ganti resolver/DNS di aplikasi
   bila ada pilihannya, atau pakai jaringan lain.
4. **Lihat log server saat mencoba menyambung:**

   ```bash
   journalctl -u slowdns-multi -f
   ```

   - Muncul `begin session` = handshake berhasil; kalau setelah itu
     putus, masalahnya di jalur SSH (Dropbear mati / port upstream).
   - Tidak ada log sama sekali = query DNS tidak sampai ke server.
     Cek delegasi (langkah 3 di atas), firewall UDP 53 di penyedia,
     dan record DNS.
   - `unexpected client payload` = pubkey salah, atau mode kunci
     menyala dan client bukan 1FTunnel 0.7.22+.

## 7. Perintah berguna

```bash
systemctl status slowdns-multi --no-pager   # status service
journalctl -u slowdns-multi -f              # log langsung
journalctl -u slowdns-multi -n 50           # 50 baris log terakhir
cat /etc/slowdns-multi/server.pub           # public key
```

## Versi

- dnstt `v1.20260501.0` + 1FORCR `sc-fast22`
- SHA-256 amd64: `4a18b7089fe00c64afdd2a946a46d9ff9955443da2135339890a494afe8afac0`
- SHA-256 arm64: `e8ff391a85c6ab52519d902ec45bd18cb7c42f56f239a166eea5484395146be1`
