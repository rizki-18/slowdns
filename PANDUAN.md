# Panduan SlowDNS R18 v4.7.1 — Satu Binary

SlowDNS v4.7.1 adalah **satu binary dan satu layanan**
(`slowdns.service`, jalan sebagai user khusus `slowdns`, bukan
root) yang dengar langsung di **UDP 53**. Susunan lama tiga proses
(FT + R18 + demux) sudah tidak dipakai.

Panduan ini membahas **NS jalur SSH**, yaitu NS yang dipakai
R18VPN dan aplikasi DNSTT umum untuk masuk ke SSH (Dropbear) di
VPS. Keterangan yang perlu disalin sesudah instalasi:

- **NS SSH** — domain NS yang diisi saat instalasi, tersimpan di
  `/etc/slowdns/domain`.
- **Key** — isi `/etc/slowdns/pubkey`, satu key **64 hex**. Inilah
  key yang diberikan ke pelanggan.
- **Port** — **53 (UDP)**.
- **Query** — SVCB, HTTPS, DNSKEY, TXT, NULL, A, AAAA, NS, CNAME,
  MX, SRV. Query SVCB dan HTTPS penting di jaringan seluler yang
  menyaring query TXT bernama panjang.

Pasangannya, `/etc/slowdns/privkey`, adalah kunci rahasia server
(izin file 600). Jangan pernah membagikan `privkey` ke siapa pun;
yang dibagikan hanya NS, `pubkey`, dan port di atas. Key lama
48 hex (mesin R18 lama) tidak didukung lagi.

Catatan: keterangan/status installer mungkin juga menampilkan
baris NS Xray bawaan binary. Itu dibiarkan apa adanya; untuk
pemakaian SSH, yang dipakai adalah NS SSH di atas.

## Persiapan

- VPS Linux **amd64 atau arm64**, akses **root**.
- **UDP 53** dibuka di firewall VPS.
- Record **NS** untuk domain NS SSH sudah terdelegasi ke host
  VPS ini (mis. di Cloudflare: record NS menunjuk ke hostname
  VPS, dan hostname itu punya record A ke IP VPS).

## Install

Unduh installer dari repo ini, lalu jalankan sebagai root:

```bash
curl -fsSL -o slowdns.sh \
  https://raw.githubusercontent.com/rizki-18/slowdns/main/slowdns.sh
bash slowdns.sh install
```

Installer berwarna dan bernomor langkah: memeriksa arsitektur,
menanyakan domain NS SSH, mengambil binary
(`slowdns-linux-amd64`/`slowdns-linux-arm64`) dan memeriksa
SHA-256-nya, memasang binary ke `/usr/local/bin/slowdns` beserta
key dan unit layanan, membersihkan aturan UDP lama, lalu
menyalakan dan memeriksa layanan. Banner sukses hanya tampil
bila layanan benar-benar aktif.

Non-interaktif, domain NS bisa diberikan lewat variabel
lingkungan:

```bash
SLOWDNS_DOMAIN=ns.contoh.id bash slowdns.sh install
```

Sesudah selesai, salin keterangan akhir instalasi: NS SSH, Key
64 hex, Port UDP 53, dan Query. Itulah yang diisi di aplikasi
klien.

## Status

```bash
bash slowdns.sh status
systemctl status slowdns
```

`status` menampilkan NS, key, port, query, dan keadaan layanan
`slowdns` (aktif/mati).

## Uninstall

```bash
bash slowdns.sh uninstall
```

Uninstall menghentikan layanan dan menghapus unit, binary, dan
konfigurasi `/etc/slowdns`. Key dan konfigurasi lama dicadangkan
dulu ke `/var/backups/slowdns-hapus-<tanggal-jam>`; cadangan itu
berisi `privkey`, jadi perlakukan sebagai rahasia dan hapus
sendiri bila sudah tidak diperlukan.

## Upgrade dari SlowDNS lama: bersih total dulu, baru pasang dari nol

Pemakai susunan lama (FT + R18 + demux, atau nama sementara v4.7)
**wajib membersihkan SlowDNS lama sampai bersih total dulu**,
baru memasang v4.7.1 dari nol dengan `bash slowdns.sh install`.
Jangan menimpa susunan lama begitu saja, supaya tidak ada unit,
binary, config, atau redirect UDP sisa yang tertinggal.

Perhatian: penghapusan total di bawah ini menghapus key lama
secara permanen. Sesudah pasang dari nol, key yang terbentuk
adalah key baru, jadi config pelanggan harus diperbarui memakai
NS + key baru itu.

Ringkasan perintah penghapusan total yang aman (jalankan sebagai
root; layanan dihentikan lewat systemd, tanpa `pkill`):

```bash
systemctl disable --now slowdns slowdns-r18 slowdns-r18-demux slowdns-gabungan 2>/dev/null || true
rm -f /etc/systemd/system/slowdns.service \
      /etc/systemd/system/slowdns-r18.service \
      /etc/systemd/system/slowdns-r18-demux.service \
      /etc/systemd/system/slowdns-gabungan.service
rm -rf /etc/systemd/system/slowdns.service.d \
       /etc/systemd/system/slowdns-r18.service.d \
       /etc/systemd/system/slowdns-r18-demux.service.d \
       /etc/systemd/system/slowdns-gabungan.service.d
rm -f /usr/local/bin/slowdns /usr/local/bin/slowdns-r18 \
      /usr/local/bin/r18dns-demux /usr/local/bin/slowdns-gabungan \
      /usr/bin/slowdns
rm -rf /etc/slowdns /etc/slowdns-r18 /etc/slowdns-gabungan
for p in 5300 5301 5353; do
  while iptables -t nat -C PREROUTING -p udp --dport 53 \
        -j REDIRECT --to-ports "$p" 2>/dev/null; do
    iptables -t nat -D PREROUTING -p udp --dport 53 \
      -j REDIRECT --to-ports "$p"
  done
done
systemctl daemon-reload
systemctl reset-failed slowdns slowdns-r18 slowdns-r18-demux \
  slowdns-gabungan 2>/dev/null || true
```

Sesudah bersih total, jalankan `bash slowdns.sh install` dan isi
satu domain NS SSH. (Beda halnya bila v4.7.1 sudah terpasang dan
installer dijalankan lagi: key yang sudah ada dipertahankan,
jadi config pelanggan tidak berubah.)
