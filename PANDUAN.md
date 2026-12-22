# Panduan SlowDNS R18VPN (susunan demux)

Lihat README.md untuk susunan resmi. Ringkasnya: delegasikan domain NS
live dan `staging.<live>` ke VPS, jalankan `bash slowdns.sh`, lalu
`bash slowdns.sh status` menampilkan kedua domain, pubkey dnstt, dan
lokasi key R18.

- Aplikasi DNSTT umum: host NS = domain live, pubkey = isi
  `/etc/slowdns/server.pub`.
- R18VPN: Domain NS = `staging.<live>`, Key = isi
  `/etc/slowdns-r18/server.key` (rahasia, jangan disebar).
- Cek layanan: `systemctl status slowdns slowdns-r18 slowdns-r18-demux`.
- Redirect UDP 53 hanya satu, ke demux 5353. Jangan menambah redirect
  53 ke 5300.
