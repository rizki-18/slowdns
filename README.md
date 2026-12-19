# SlowDNS R18

Pasangan client/server SlowDNS sendiri untuk R18VPN.

- Qtype: TXT, DHCID, AAAA
- Auto memilih resolver/qtype dengan ms handshake tercepat di awal
- Qtype bisa dipilih manual di editor R18VPN: `auto`, `txt`, `dhcid`, `aaaa`
- Server upstream bawaan Dropbear `127.0.0.1:109`
- Port server UDP 5300, redirect UDP 53

Pasang di VPS:

```bash
curl -fsSL https://raw.githubusercontent.com/rizki-18/slowdns/main/slowdns.sh -o slowdns.sh
bash slowdns.sh
```

Status:

```bash
bash slowdns.sh status
```

Domain NS harus didelegasikan ke VPS. Key yang tampil di status diisi ke kolom
Key SlowDNS di R18VPN.
