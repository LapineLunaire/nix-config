# Network access

## Sparkle endpoints

Sparkle is `10.28.33.1` and each guest is `10.28.33.<registry index>`. The DMZ is `10.28.32.0/23` with gateway `10.28.32.1`. Trusted clients are `10.28.64.0/24`, `10.28.96.0/24`, `10.100.0.0/24`, and `10.1.0.0/24`.

Internal DNS serves the direct-access names: SMB at `//vault.lunaire.moe` (`10.28.33.17`), and Git SSH at `git-ssh.lunaire.moe` (`10.28.33.20`). The DNS server is `10.28.33.10`.

These HTTPS names use `.lunaire.moe` and admit trusted clients plus the listed callers. A listed guest also needs a bridge rule to reach proxy; see the guest source table.

| Name | Backend | Additional callers |
|---|---|---|
| `auth` | authelia:9091 | forgejo, pgadmin, uptime-kuma |
| `git` | forgejo:3000 | DMZ, ci-runner, uptime-kuma |
| `cache` | attic:8080 | DMZ |
| `pga` | pgadmin:5000 | uptime-kuma |
| `up` | uptime-kuma:3001 | - |
| `vw` | vaultwarden:8222 | uptime-kuma |
| `kv` | kavita:5000 | uptime-kuma |
| `qbt` | qbittorrent:4000 | uptime-kuma |
| `ha` | homeassistant:8123 | uptime-kuma |
| `gf` | monitoring:3000 | uptime-kuma |
| `misc` | proxy's read-only `/srv/misc` file server | uptime-kuma |

## Sparkle firewall

`sfp0` and the guest taps join `dmz0`. The bridge drops unlisted forwarding, validates each guest's Ethernet source MAC, IPv4 source, and ARP sender IPv4 before conntrack, drops frames from `sfp0` that use a guest's MAC or IPv4 address or Sparkle's, drops other guest protocols, and allows valid ARP and established or related traffic. Traffic to Sparkle itself uses the host input firewall. Inspect the bridge rules with `doas nft list table bridge dmz`.

Client rules match traffic arriving on `sfp0`. LAN is `10.28.64.0/24`.

| Client source | Destination | New flows allowed |
|---|---|---|
| Trusted | sparkle, forgejo | SSH |
| Trusted and DMZ | proxy | HTTP TCP 80; HTTPS TCP/UDP 443; vhost allowlists also apply |
| Trusted | vault | SMB TCP 139 and 445 |
| Trusted | All guests | ICMP echo |
| LAN and gateway | vault | NetBIOS UDP 137 and 138; WSD TCP 5357 |
| Any via sfp0 | vault | mDNS to 224.0.0.251; WSD to 239.255.255.250 |
| Any via sfp0 | dns | TCP/UDP 53 |

| Guest source | Local destination | New flows allowed |
|---|---|---|
| proxy | Web backends in the HTTPS table | Listed backend ports |
| uptime-kuma, forgejo, pgadmin, ci-runner | proxy | HTTPS TCP/UDP 443 |
| uptime-kuma | sparkle, forgejo | SSH checks |
| monitoring | sparkle and all guests | Node exporter TCP 9100 |
| attic, authelia, forgejo, vaultwarden, pgadmin, uptime-kuma | postgres | TCP 5432; uptime-kuma has no database role |
| proxy, kavita, qbittorrent | vault | NFSv4 TCP 2049 |
| All guests | dns | TCP/UDP 53 |

Egress rules without a destination exclude `10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`, `100.64.0.0/10`, `169.254.0.0/16`, and `224.0.0.0/3`; rules with an explicit destination can reach those ranges. ICMP rules allow echo requests only.

| Guest | Access outside the DMZ |
|---|---|
| postgres, attic, pgadmin | None |
| dns | DNS-over-TLS to 1.1.1.1 and 1.0.0.1 |
| authelia | SMTP submission |
| proxy | HTTPS; TCP/UDP DNS; WireGuard to Sparxie |
| qbittorrent | UDP 51820; the application runs in `qbtvpn` |
| uptime-kuma | Any TCP/UDP; ICMP echo, including 10.69.69.69 |
| vault | SMTP submission; mDNS and WSD groups; WSD replies to the LAN and gateway |
| ci-runner, homeassistant | Any TCP/UDP; ICMP echo |
| forgejo | TCP 22, 80, 443, 587, and 9418 |
| kavita, monitoring, vaultwarden | TCP 80, 443, and 587 |

The rules come from `hosts/sparkle/dmz-bridge.nix`, the guest input firewalls, and `microvmGuest.egress`. The bridge and guest firewall restrict qBittorrent's UI, which `qbittorrent-webui.socket` passes into `qbtvpn`.

Proton assigns qBittorrent's incoming port over NAT-PMP, so its WireGuard configuration must be generated with NAT-PMP enabled. `qbtvpn-port-forward` renews the mapping and restarts qBittorrent when the port changes. `/run/qbtvpn-port-forward/port` holds the last mapped port.

## Sparxie and public tunnel

| Service | Ports |
|---|---|
| Caddy HTTP and HTTPS | TCP 80; TCP/UDP 443 |
| ejabberd XMPP, uploads, file transfers, and TURN | TCP 5222, 5223, 5269, 5443, 7777; UDP 3478, 49152-49500 |
| WireGuard | UDP 47329 |
| SSH | TCP 22 |

SSH also requires a source address in the SOPS IPv4 or IPv6 allowlist; this applies to loopback and tunnel sources too. Recover a stale allowlist through the Hetzner console. The ejabberd admin interface listens on loopback; from an allowlisted address, run `ssh -N -L 5280:127.0.0.1:5280 carmilla@46.225.108.230` and open `http://127.0.0.1:5280/admin/`.

The ejabberd HTTP API also requires the admin account, even through the SSH tunnel. For local account management, run `doas -u ejabberd ejabberdctl`; it cannot reach the node as root.

HTTP uploads expire after 180 days. TURN refuses to relay to loopback and private addresses.

Sparxie's Caddy serves `bunny.enterprises`, `chat.bunny.enterprises`, `matrix.bunny.enterprises`, and `pub.bunny.enterprises`; ejabberd serves XMPP for `bunny.enterprises`. `pub.bunny.enterprises` requires basic auth and is reverse-proxied over `wg0` to the proxy guest at `10.73.212.0:9000`, where Caddy serves `/srv/misc`, a read-only NFS mount of the vault guest's `/vault/misc`. The proxy firewall allows port 9000 only on `wg0`.

The proxy guest initiates WireGuard to `46.225.108.230:47329` with a 25-second keepalive. Sparxie's tunnel address is `10.73.212.1`, and each peer allows only the other's `/32`. Both peers also mix a preshared key into the handshake, which protects the tunnel against quantum attacks on Curve25519; a peer without the same key cannot connect. Requests to port 9000 travel inside the tunnel, so the bridge sees only the WireGuard UDP flow and needs no TCP 9000 rule.

### Rotate the tunnel keys

`hosts/sparkle/tunnel-web.yaml` holds both private keys and the preshared key, and `hosts/sparkle/tunnel-web.nix` holds both public keys. Each peer can decrypt the other's private key, which gains it nothing: each key is accepted only by the other peer, which already has the file. Encrypting needs no age key, so this works from any checkout. Run it from the repository root inside `nix shell --inputs-from . nixpkgs#wireguard-tools nixpkgs#sops`:

```sh
proxy=$(wg genkey) sparxie=$(wg genkey)
printf 'proxy-private-key: %s\nsparxie-private-key: %s\npreshared-key: %s\n' "$proxy" "$sparxie" "$(wg genpsk)" \
  | command sops --config .sops.yaml encrypt --filename-override hosts/sparkle/tunnel-web.yaml /dev/stdin \
  > hosts/sparkle/tunnel-web.yaml
sed -i -e "s|proxyPublicKey = \".*\";|proxyPublicKey = \"$(wg pubkey <<< "$proxy")\";|" \
  -e "s|sparxiePublicKey = \".*\";|sparxiePublicKey = \"$(wg pubkey <<< "$sparxie")\";|" \
  hosts/sparkle/tunnel-web.nix
unset proxy sparxie
```

The tunnel is down from the moment one side has the new keys until the other follows, so deploy Sparkle and Sparxie together.
