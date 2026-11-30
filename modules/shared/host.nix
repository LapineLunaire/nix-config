{
  config,
  lib,
  ...
}: {
  options.host = {
    flakePath = lib.mkOption {
      type = lib.types.str;
      description = "Path to this host's flake checkout.";
    };

    trustedTCPPorts = lib.mkOption {
      type = lib.types.listOf lib.types.port;
      default = [];
      description = "Additional TCP ports restricted like SSH to trusted subnets and connections.";
    };

    trustedPortsNft = lib.mkOption {
      type = lib.types.str;
      default = lib.concatMapStringsSep ", " toString (config.services.openssh.ports ++ config.host.trustedTCPPorts);
      readOnly = true;
      description = "The SSH ports and host.trustedTCPPorts, formatted for nftables sets.";
    };

    dnsApiTokenSecret = lib.mkOption {
      type = lib.types.str;
      description = "SOPS secret containing the zone-scoped Cloudflare DNS API token.";
    };
  };
}
