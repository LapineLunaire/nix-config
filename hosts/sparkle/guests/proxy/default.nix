{
  net,
  sparxieWan,
  tunnelWeb,
  ...
}: {
  imports = [
    ../../../../modules/nixos/services/caddy.nix
    ../../../../modules/nixos/networking/wireguard-tunnel.nix
    ./vhosts.nix
  ];

  host.dnsApiTokenSecret = "lunaire-moe-dns-api-token";

  host.wireguardTunnel = {
    inherit (tunnelWeb) prefixLength sopsFile;
    local = {
      ip = tunnelWeb.proxyAddress;
      privateKey = "proxy-private-key";
    };
    peer = {
      ip = tunnelWeb.sparxieAddress;
      publicKey = tunnelWeb.sparxiePublicKey;
      endpoint = "${sparxieWan.ipv4}:${toString sparxieWan.wireguardPort}";
    };
  };

  microvm = {
    vcpu = 2;
    mem = 1024;
    initialBalloonMem = 256;
  };

  fileSystems."/srv/misc" = net.nfsMount {
    export = "/vault/misc";
    readOnly = true;
  };

  # Bring up the tunnel before Caddy binds its address.
  systemd.services.caddy.after = ["wg-quick-wg0.service"];
  systemd.services.caddy.wants = ["wg-quick-wg0.service"];

  # Allow HTTPS APIs and DNS-01 propagation checks against public authoritative servers.
  microvmGuest.egress = [
    {
      proto = "tcp";
      ports = [443];
    }
    {
      proto = "udp";
      ports = [53];
    }
    {
      proto = "tcp";
      ports = [53];
    }
    {
      proto = "udp";
      ports = [sparxieWan.wireguardPort];
      destinations = [sparxieWan.ipv4];
    }
  ];

  sops.defaultSopsFile = ./secrets.yaml;
  sops.secrets."lunaire-moe-dns-api-token" = {};
}
