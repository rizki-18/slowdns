# SlowDNS R18 generasi v4.1 — catatan rilis (draf README/PANDUAN)

Mesin R18 diperbarui ke generasi v4.1 (bangun ulang client+server,
sumber di repo privat r18vpn-project). Perbaikan utamanya di sisi
klien aplikasi: polling downstream agresif, jendela upstream lebih
besar, dan retransmisi berbasis RTT — downstream terukur naik
sekitar 4x pada RTT resolver 80 ms, upstream sekitar 3-5x, dengan
jumlah query yang nyaris sama.

## Kewajiban pasangan versi

Protokol R18 v4.1 TIDAK kompatibel dengan generasi lama:

- Server v4.1 hanya bisa dipakai R18VPN **v1.6.59+**.
- Aplikasi v1.6.59+ hanya bisa memakai server R18 v4.1.
- Naikkan aplikasi dan server **bersamaan**. Config lama tetap
  berlaku: domain NS dan key R18 tidak berubah, install ulang
  script mempertahankan keduanya.
- Mesin FT (dnstt umum) tidak berubah dan tetap terbuka untuk
  semua aplikasi DNSTT.

## Upgrade server

Jalankan ulang `slowdns.sh` seperti biasa; script membackup
binary, unit, dan konfigurasi lama ke `/var/backups/` sebelum
memasang yang baru. Untuk rollback, kembalikan binary
`slowdns-r18` dari folder backup tersebut lalu
`systemctl restart slowdns-r18`, dan pakai kembali aplikasi
versi sebelumnya.

## v4.2 (perbaikan AAAA)

Resolver publik mengacak urutan record AAAA sehingga respons
downstream gagal autentikasi dan koneksi R18 via AAAA putus.
v4.2 memberi indeks pada tiap record AAAA, poll tetap jalan saat
upstream belum ter-ACK, dan chunk ekor tumpang-tindih tidak
dibuang. Khusus qtype AAAA, server v4.2 wajib dipasangkan
dengan R18VPN v1.6.60+; TXT/DHCID tidak berubah.


## Perbaikan sesi probe (v4.2 final)

Probe scanner tidak lagi mendial target: server baru mendial
Dropbear saat Data/Poll pertama. Sebelumnya tiap probe menumpuk
koneksi unauthenticated dari 127.0.0.1 sampai batas per-IP
Dropbear penuh, lalu koneksi data ditutup tanpa banner SSH.
Sesi probe dan sesi tertutup kini dibersihkan dalam 1 menit.
