{
  config,
  lib,
  ...
}: {
  sops.secrets."samba-username" = {};
  sops.secrets."samba-password" = {};
  sops.templates."samba-credentials".content = ''
    username=${config.sops.placeholder."samba-username"}
    password=${config.sops.placeholder."samba-password"}
  '';

  fileSystems = let
    carmilla = config.users.users.carmilla;
  in
    lib.mapAttrs (_: share: {
      device = "//vault.lunaire.moe/${share}";
      fsType = "cifs";
      options = [
        "credentials=${config.sops.templates."samba-credentials".path}"
        "uid=${toString carmilla.uid}"
        "gid=${toString config.users.groups.${carmilla.group}.gid}"
        "seal"
        "nosuid"
        "nodev"
        "noexec"
        "_netdev"
        "x-systemd.automount"
        "x-systemd.idle-timeout=60"
        "x-systemd.mount-timeout=5s"
      ];
    }) {
      "/home/carmilla/vault" = "carmilla";
      "/home/carmilla/torrents" = "torrents";
    };
}
