let
  registry = import ./guest-registry.nix;
  dmz = import ./dmz-net.nix;
  trustedSubnets = import ../trusted-subnets.nix;
  # Include the router that repeats LAN discovery.
  discoverySources = [trustedSubnets.lan dmz.gateway];
  names = builtins.attrNames registry;
  vmAddress = builtins.mapAttrs (_: vm: "${dmz.guestPrefix}.${toString vm.index}") registry;
  # Guests whose registry entry sets this flag.
  flagged = flag: builtins.filter (name: registry.${name}.${flag} or false) names;
  postgresDatabases = flagged "database";
  addressesNft = guests: builtins.concatStringsSep ", " (map (name: vmAddress.${name}) guests);
in {
  inherit vmAddress postgresDatabases discoverySources;
  discoverySourcesNft = builtins.concatStringsSep ", " discoverySources;
  tapsNft = builtins.concatStringsSep ", " (map (name: "\"${name}\"") names);
  # Pin each tap to its assigned IPv4 address.
  guestIdentityNft = builtins.concatStringsSep ", " (map (name: "\"${name}\" . ${vmAddress.${name}}") names);
  # The guests with a database, pgadmin, and uptime-kuma for its port check.
  postgresClientsNft = addressesNft (postgresDatabases ++ ["pgadmin" "uptime-kuma"]);
  postgresPort = 5432;
  # Exports specify paths and modes; this list controls network access.
  nfsClientsNft = addressesNft (flagged "nfs");
  nfsPort = 2049;
  # A mount of one of vault's exports. Automount, so a vault outage only affects file access and does not stop the services.
  nfsMount = {
    export,
    readOnly ? false,
  }: {
    device = "${vmAddress.vault}:${export}";
    fsType = "nfs4";
    options =
      (
        if readOnly
        then ["ro"]
        else []
      )
      ++ ["nosuid" "nodev" "_netdev" "x-systemd.automount" "x-systemd.mount-timeout=20" "x-systemd.idle-timeout=600" "noatime"];
  };
  nodeExporterPort = 9100;
}
