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

## v4.3 (pasangan R18VPN v1.6.61)

Peningkatan kecepatan SlowDNS R18, wire TIDAK berubah dan
kompatibel dua arah dengan v4.2/v1.6.60:

- DHCID masuk mode auto dan qtype berkapasitas besar (TXT/DHCID
  420 B) diutamakan di atas AAAA (90 B). Sebelumnya jaringan yang
  memblokir TXT jatuh ke AAAA walau DHCID hidup.
- Poll downstream paralel 4x dengan offset; poll segera sesudah
  data upstream (ping diam lab 584 -> 77 ms @RTT 40 ms).
- Cap antrean kedua ujung + pangkas buffer server; chunk
  upstream dinamis maks 92 B.
- Lab RTT 40 ms, auto dengan TXT diblokir (kondisi lapangan):
  downstream 2,12 -> 32,56 KiB/s, upstream 13,1 -> 19,7 KiB/s,
  ping di belakang bulk 32 KiB 15,0 -> 2,1 dtk. Angka lapangan
  bergantung resolver/operator.
- Naikkan server dan aplikasi bersamaan untuk kecepatan penuh;
  config lama (key/domain) tetap berlaku.

## v4.4 (pasangan R18VPN v1.6.62)

Ember besar downstream SlowDNS R18:

- Jawaban poll downstream diperbesar: total jawaban maks
  1100 B (termasuk question), payload ember DHCID 871 B dan
  TXT 512 B, menggantikan cap lama 420 B untuk klien baru.
  Record ember berindeks sehingga tahan pengacakan urutan
  record oleh resolver; AAAA tidak berubah.
- Ember hanya diberikan ke klien yang memberi penanda
  kemampuan (R18VPN v1.6.62+) dengan EDNS cukup besar pada
  qtype TXT/DHCID. Klien lama tidak berpenanda dan tetap
  menerima format/cap 420 B persis seperti v4.3, jadi server
  v4.4 kompatibel dengan aplikasi lama.
- Bila jalur resolver/operator memotong jawaban besar,
  probe/sesi otomatis turun kembali ke cap 420 B dan koneksi
  tetap jalan (fallback 420).
- Lab RTT 40 ms, downstream 256 KiB hash cocok: DHCID
  36,5 -> 69,2 KiB/s, TXT ember 43,6 KiB/s; ping tidak
  memburuk. Angka lapangan bergantung resolver/operator.
- Naikkan server dan aplikasi bersamaan untuk ember besar;
  config lama (key/domain) tetap berlaku.

## v4.5 (pasangan R18VPN v1.6.63) — qtype gabungan

Kedua mesin kini melayani daftar qtype yang sama:

- Mesin R18 naik ke generasi v4.5 dan mesin FT (dnstt) diganti
  fork dnstt; keduanya melayani qtype Auto/TXT/DHCID/AAAA/NULL/
  NS/CNAME/MX/SRV/A. Satu daftar Query di aplikasi berlaku untuk
  kedua mesin, tanpa pilihan yang dimatikan berdasarkan key.
- Jawaban berindeks sehingga tahan pengacakan urutan record oleh
  resolver; ember besar downstream v4.4 (total jawaban maks
  1100 B, fallback otomatis 420 B) tetap dipertahankan.
- Kompatibel klien lama: qtype dan format lama (TXT/DHCID/AAAA,
  cap 420 untuk klien tanpa penanda ember) tetap jalan persis,
  jadi aplikasi lama tidak putus oleh server v4.5.
- Qtype baru (NULL/NS/CNAME/MX/SRV/A, dan qtype selain TXT di
  mesin FT) butuh R18VPN **v1.6.63+**. Naikkan server dan
  aplikasi bersamaan untuk qtype baru.
- Config lama tetap berlaku: domain NS dan kedua key (FT dan
  R18) tidak berubah, install ulang script mempertahankan
  keduanya. Mesin FT tetap terbuka untuk aplikasi DNSTT umum
  pada qtype TXT seperti sebelumnya.
- Upgrade/rollback sama seperti sebelumnya: jalankan ulang
  `slowdns.sh` (backup otomatis ke `/var/backups/`); rollback
  kembalikan binary `slowdns` dan `slowdns-r18` dari folder
  backup lalu restart kedua layanan.
