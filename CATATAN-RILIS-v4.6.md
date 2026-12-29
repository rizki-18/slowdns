# SlowDNS v4.6

Perbaikan keamanan dan kejujuran installer (audit 2026-12-29):

- Mesin R18: parser DNS dibatasi maks 10 lompatan pointer kompresi.
  Satu paket jahat berpointer berputar tidak lagi bisa menggantung
  server (CPU penuh) untuk semua pengguna.
- Installer menolak arm64 di awal dengan pesan jelas, karena binary
  demux untuk arm64 belum tersedia. Sebelumnya install arm64 gagal
  di tengah jalan.
- Cek status menyamarkan key R18 (6 karakter awal + 6 akhir).
  Key utuh hanya tampil bila diminta eksplisit:
  `SLOWDNS_TAMPIL_KEY=1 slowdns.sh status`

Binary FT (dnstt) dan demux tidak berubah. Binary R18 amd64 + arm64
dibangun ulang dari sumber r18dns yang sama dengan produksi, ditambah
batas parser di atas.
