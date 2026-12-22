# Panduan SlowDNS R18VPN (FT + R18 otomatis)

Installer otomatis memasang kedua mesin + demux, tanpa pilihan mesin.
Satu domain NS yang diisi menghasilkan dua Ns:

- **Ns FT** = domain yang diisi, untuk aplikasi DNSTT umum.
  Key FT = isi `/etc/slowdns/server.pub`.
- **Ns R18** = `r18.` + domain yang diisi, khusus R18VPN.
  Key R18 = isi `/etc/slowdns-r18/server.key` (rahasia, jangan disebar).
- **Port** = 53 untuk keduanya.

Langkah:

- Delegasikan domain NS dan subdomain `r18.`-nya ke VPS.
- Jalankan `bash slowdns.sh`, isi domain NS bila ditanyakan.
- Salin keterangan akhir instalasi: Ns FT, Ns R18, Key FT, Key R18, Port.
- `bash slowdns.sh status` menampilkan keterangan dan keadaan layanan.
- Cek layanan: `systemctl status slowdns slowdns-r18 slowdns-r18-demux`.
- Redirect UDP 53 hanya satu, ke demux 5353. Jangan menambah redirect lain.
- Install ulang mempertahankan kedua key; domain lama
  `staging.<domain>` dipindah menjadi `r18.<domain>`.
