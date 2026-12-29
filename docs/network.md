# Network access

This guide lists the addresses, names, and firewall rules of Sparkle, its guests, and Sparxie. Use it to find what can reach what, and where each rule is set.

## Sparkle addresses and names

| What | Address |
|---|---|
| Sparkle | `10.28.33.1` |
| Each guest | `10.28.33.<registry index>` |
| DMZ | `10.28.32.0/23`, with gateway `10.28.32.1` |
| Trusted clients | `10.28.64.0/24`, `10.28.96.0/24`, `10.100.0.0/24`, and `10.1.0.0/24` |
| LAN | `10.28.64.0/24` |
| DNS server | `10.28.33.10` |

The DMZ is the network that Sparkle's `sfp0` interface and its guests are on.

Internal DNS serves these names for direct access:

- SMB at `//vault.lunaire.moe` (`10.28.33.17`)
- Git over SSH at `git-ssh.lunaire.moe` (`10.28.33.20`)

### HTTPS names

These HTTPS names end in `.lunaire.moe`. Each admits trusted clients and the callers listed in the table. A listed guest also needs a bridge rule to reach proxy: see [Traffic from guests](#traffic-from-guests).

| Name | Backend | Other callers |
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

The rules come from `hosts/sparkle/dmz-bridge.nix`, the guests' input firewalls, and `microvmGuest.egress`.

`sfp0` and the guests' tap interfaces join the bridge `dmz0`. The bridge:

- drops forwarded traffic that no rule allows
- checks each guest's Ethernet source MAC, IPv4 source, and ARP sender IPv4 before connection tracking
- drops frames from `sfp0` that use a guest's MAC address, or the IPv4 address of a guest or of Sparkle
- drops other guest protocols
- allows valid ARP, and traffic that belongs to an established or related connection

Traffic to Sparkle itself goes through the host's input firewall. To inspect the bridge rules, run `doas nft list table bridge dmz`.

### Traffic from clients

These rules match traffic that arrives on `sfp0`.

| Client source | Destination | New connections allowed |
|---|---|---|
| Trusted | sparkle, forgejo | SSH |
| Trusted and DMZ | proxy | HTTP TCP 80; HTTPS TCP/UDP 443; the vhost allowlists also apply |
| Trusted | vault | SMB TCP 139 and 445 |
| Trusted | All guests | ICMP echo |
| LAN and gateway | vault | NetBIOS UDP 137 and 138; WSD TCP 5357 |
| Any, through sfp0 | vault | mDNS to 224.0.0.251; WSD to 239.255.255.250 |
| Any, through sfp0 | dns | TCP/UDP 53 |

### Traffic from guests

| Guest source | Destination in the DMZ | New connections allowed |
|---|---|---|
| proxy | Web backends in the [HTTPS table](#https-names) | The backend ports listed there |
| uptime-kuma, forgejo, pgadmin, ci-runner | proxy | HTTPS TCP/UDP 443 |
| uptime-kuma | sparkle, forgejo | SSH checks |
| monitoring | sparkle and all guests | Node exporter TCP 9100 |
| attic, authelia, forgejo, vaultwarden, pgadmin, uptime-kuma | postgres | TCP 5432; uptime-kuma has no database role |
| proxy, kavita, qbittorrent | vault | NFSv4 TCP 2049 |
| All guests | dns | TCP/UDP 53 |

### Traffic out of the DMZ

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

- A rule without a destination cannot reach `10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`, `100.64.0.0/10`, `169.254.0.0/16`, or `224.0.0.0/3`. A rule with a destination can reach those ranges.
- ICMP rules allow only echo requests.

### qBittorrent

qBittorrent runs in the `qbtvpn` network namespace. `qbittorrent-webui.socket` passes its web UI into the namespace, and the bridge and the guest firewall limit who can reach the UI.

Proton assigns qBittorrent's incoming port over NAT-PMP, so generate its WireGuard configuration with NAT-PMP turned on. `qbtvpn-port-forward` renews the port mapping, and restarts qBittorrent when the port changes. `/run/qbtvpn-port-forward/port` holds the last mapped port.

## Sparxie and the public tunnel

### Open ports

| Service | Ports |
|---|---|
| Caddy HTTP and HTTPS | TCP 80; TCP/UDP 443 |
| ejabberd XMPP, uploads, file transfers, and TURN | TCP 5222, 5223, 5269, 5443, 7777; UDP 3478, 49152-49500 |
| WireGuard | UDP 47329 |
| SSH | TCP 22 |

SSH also needs a source address in the SOPS IPv4 or IPv6 allowlist. This applies to loopback and tunnel sources too. If the allowlist is out of date, use the Hetzner console to get in.

### Sites and ejabberd

Sparxie's Caddy serves `bunny.enterprises`, `chat.bunny.enterprises`, `matrix.bunny.enterprises`, and `pub.bunny.enterprises`. ejabberd serves XMPP for `bunny.enterprises`.

- HTTP uploads expire after 180 days.
- TURN does not relay to loopback or private addresses.
- The ejabberd admin interface listens on loopback only. From an allowlisted address, run `ssh -N -L 5280:127.0.0.1:5280 carmilla@46.225.108.230`, and open `http://127.0.0.1:5280/admin/`.
- The ejabberd HTTP API also needs the admin account, even through the SSH tunnel.
- To manage accounts locally, run `doas -u ejabberd ejabberdctl`. It cannot reach the node as root.

### Public file server

`pub.bunny.enterprises` needs basic auth. Sparxie forwards it over `wg0` to the proxy guest at `10.73.212.0:9000`. There, Caddy serves `/srv/misc`, a read-only NFS mount of the vault guest's `/vault/misc`. The proxy firewall allows port 9000 only on `wg0`.

### WireGuard tunnel

- The proxy guest starts the WireGuard connection to `46.225.108.230:47329`, with a 25-second keepalive.
- Sparxie's tunnel address is `10.73.212.1`. Each peer allows only the other's `/32` address.
- Both peers also mix a preshared key into the handshake. This protects the tunnel against quantum attacks on Curve25519. A peer without the same key cannot connect.
- Requests to port 9000 travel inside the tunnel. So the bridge sees only the WireGuard UDP traffic, and needs no rule for TCP 9000.

### Change the tunnel keys

- `hosts/sparkle/tunnel-web.yaml` holds both private keys and the preshared key.
- `hosts/sparkle/tunnel-web.nix` holds both public keys.

Each peer can decrypt the other's private key. This gains it nothing: only the other peer accepts that key, and the other peer already has the file.

Encrypting needs no age key, so you can do this in any checkout. Run the commands at the repository root, inside `nix shell --inputs-from . nixpkgs#wireguard-tools nixpkgs#sops`:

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

**Deploy Sparkle and Sparxie together.** The tunnel is down from the moment one side has the new keys until the other side has them too.
