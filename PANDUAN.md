# Panduan SlowDNS R18VPN (satu Host-NS)

Lihat README.md untuk pilihan mesin. Bawaan installer adalah **R18 saja**:
satu Host-NS untuk R18VPN, tanpa dnstt umum dan tanpa demux.

- Delegasikan domain NS ke VPS, jalankan `bash slowdns.sh`, pilih
  [1] R18 saja, isi domain NS.
- R18VPN: Domain NS = domain yang diisi, Key = isi
  `/etc/slowdns-r18/server.key` (rahasia, jangan disebar).
- `bash slowdns.sh status` menampilkan mesin yang terpasang saja.
- Cek layanan: `systemctl status slowdns-r18`.
- Redirect UDP 53 hanya satu, ke 5301. Jangan menambah redirect lain.
- Pilihan [2] dnstt umum saja dan [3] keduanya+demux tersedia bila
  server juga melayani aplikasi DNSTT lain.
