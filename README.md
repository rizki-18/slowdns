# SlowDNS R18VPN — susunan demux

Satu installer memasang tiga layanan yang memilah berdasarkan domain:

- **dnstt umum** (`slowdns`, UDP 5300): domain live, terbuka untuk semua aplikasi DNSTT. Pubkey di `/etc/slowdns/server.pub`.
- **R18 staging** (`slowdns-r18`, UDP 5301): domain `staging.<live>`, pasangan R18VPN (qtype TXT/DHCID/AAAA). Key di `/etc/slowdns-r18/server.key`, isi ke kolom Key SlowDNS R18VPN.
- **demux** (`r18dns-demux`, UDP 5353): menerima redirect UDP 53 (tunggal) dan memilah query staging ke 5301, live ke 5300.

Pasang di VPS (idempoten, aman dijalankan berulang):

```bash
curl -fsSL https://raw.githubusercontent.com/rizki-18/slowdns/main/slowdns.sh -o slowdns.sh
bash slowdns.sh
bash slowdns.sh status
```

Domain NS live dan `staging.<live>` harus didelegasikan ke VPS. Upstream bawaan Dropbear `127.0.0.1:109`. Binary amd64 terverifikasi SHA256SUMS; arm64 belum tersedia untuk dnstt/demux.
