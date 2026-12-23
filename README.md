# SlowDNS R18VPN — FT + R18 Otomatis

Satu installer otomatis memasang **kedua mesin + demux**, tanpa
pertanyaan pilihan mesin. Satu domain NS ditanyakan/dibaca:

- **Ns FT** = `<domain>` — `slowdns` (dnstt umum) UDP 5300, terbuka
  untuk semua aplikasi DNSTT. Key FT adalah pubkey di
  `/etc/slowdns/server.pub`.
- **Ns R18** = `r18.<domain>` — `slowdns-r18` UDP 5301, pasangan
  R18VPN. Key R18 di `/etc/slowdns-r18/server.key` (rahasia, jangan
  disebar).
- **demux** UDP 5353 memilah akhiran Ns R18 ke mesin R18, selebihnya
  ke FT. Redirect UDP 53 -> 5353, jadi Port untuk klien **53**.

Pasang di VPS (idempoten, aman dijalankan berulang; install ulang
mempertahankan kedua key):

```bash
curl -fsSL https://raw.githubusercontent.com/rizki-18/slowdns/main/slowdns.sh -o slowdns.sh
bash slowdns.sh
bash slowdns.sh status
```

Non-interaktif: `SLOWDNS_DOMAIN=ssh-ns.domainkamu.eu.cc bash slowdns.sh`.

Sesudah instalasi berhasil installer menampilkan keterangan
Ns FT, Ns R18, Key FT, Key R18, dan Port 53.

Domain NS dan subdomain `r18.`-nya harus didelegasikan ke VPS.
Domain lama `staging.<domain>` dikenali dan dipindah menjadi
`r18.<domain>` tanpa mengganti key. Upstream bawaan Dropbear
`127.0.0.1:109`. Binary amd64 dan dnstt arm64 terverifikasi SHA256SUMS; arm64
belum tersedia untuk r18/demux.
