# SlowDNS v4.7

Satu binary gabungan menggantikan FT + R18 + demux.

- Tiga proses lama (FT UDP 5300, R18 UDP 5301, demux UDP 5353)
  diganti satu binary `slowdns-gabungan` dan satu layanan dengar
  langsung UDP 53. Binary FT, R18, demux, dan legacy dihapus dari
  repo.
- Jalur dalam satu binary: SSH (1FTunnel/R18VPN/DNSTT umum),
  1FTunnel Xray dipilah path WebSocket, DeemXray diteruskan mentah
  ke inbound DNSTT Xray, slot forward HC/Surya ke binary resmi
  loopback.
- Query lengkap: SVCB, HTTPS, DNSKEY, TXT, NULL, A, AAAA, NS,
  CNAME, MX, SRV. SVCB/HTTPS menembus jaringan seluler yang
  menyaring TXT bernama panjang.
- Mesin R18 dihapus total, hanya dnstt. Key wajib 64 hex; key FT
  lama dipertahankan saat upgrade, config pelanggan tetap jalan.
  Config key 48 hex lama tidak didukung lagi.
- Sumber binary ikut diterbitkan di `src/` (berbasis dnstt CC0),
  binary amd64 dan arm64 dibangun dari sumber itu. Demux lama yang
  sumbernya hilang tidak dipakai lagi, dan arm64 sekarang didukung.
- Installer ditulis ulang berwarna bernomor langkah, banner jujur
  memeriksa layanan aktif, pengecualian DNAT udp-custom port 53,
  layanan jalan sebagai user khusus, uninstall bersih dengan
  cadangan key.
- Jawaban poll kosong dikirim langsung berisi satu record kosong,
  ukuran respons downstream adaptif aman untuk seluler, cache
  query duplikat anti-bengong.
