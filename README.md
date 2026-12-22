# SlowDNS R18VPN — satu Host-NS

Satu installer, pilihan mesin saat install:

1. **R18 saja (bawaan)** — `slowdns-r18` UDP 5301, satu Host-NS,
   pasangan R18VPN. Key di `/etc/slowdns-r18/server.key`, isi ke kolom
   Key SlowDNS R18VPN (rahasia, jangan disebar). Redirect UDP 53 -> 5301.
2. **dnstt umum saja** — `slowdns` UDP 5300, terbuka untuk semua aplikasi
   DNSTT. Pubkey di `/etc/slowdns/server.pub`. Redirect UDP 53 -> 5300.
3. **Keduanya + demux** — dnstt 5300 domain live, R18 5301 domain
   `staging.<live>`, demux 5353 memilah akhiran. Redirect UDP 53 -> 5353.

Pasang di VPS (idempoten, aman dijalankan berulang; berpindah pilihan
membersihkan mesin yang tidak dipilih):

```bash
curl -fsSL https://raw.githubusercontent.com/rizki-18/slowdns/main/slowdns.sh -o slowdns.sh
bash slowdns.sh
bash slowdns.sh status
```

Non-interaktif: `SLOWDNS_MODE=r18|dnstt|keduanya SLOWDNS_DOMAIN=ssh-ns.domainkamu.eu.cc bash slowdns.sh`.

Domain NS harus didelegasikan ke VPS. Upstream bawaan Dropbear
`127.0.0.1:109`. Binary amd64 terverifikasi SHA256SUMS; arm64 belum
tersedia untuk dnstt/demux.
