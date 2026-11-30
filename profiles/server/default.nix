{lib, ...}: {
  imports = [
    ../nixos.nix
    ../../modules/nixos/system/zram.nix
    ../../modules/nixos/services/zfs.nix
    ../../modules/nixos/services/borg-backup.nix
    ../../modules/nixos/nix/auto-update.nix
  ];

  time.timeZone = lib.mkDefault "UTC";

  systemd.network.enable = lib.mkDefault true;
  # Otherwise dhcpcd runs next to networkd.
  networking.useDHCP = false;
}
