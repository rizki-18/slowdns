# SlowDNS v4.7.1

- Nama disederhanakan jadi normal: binary `slowdns-linux-amd64` /
  `slowdns-linux-arm64`, terpasang `/usr/local/bin/slowdns`,
  layanan `slowdns.service`, konfigurasi `/etc/slowdns/`.
- Installer memigrasi konfigurasi v4.7 yang sudah terpasang ke
  tempat baru tanpa mengganti key dan domain, jadi config
  pelanggan tetap jalan.
- Tidak ada perubahan protokol: query SVCB, HTTPS, DNSKEY, TXT,
  NULL, A, AAAA, NS, CNAME, MX, SRV tetap sama, key 64 hex.
- Pasangan aplikasi R18VPN v1.6.69.
