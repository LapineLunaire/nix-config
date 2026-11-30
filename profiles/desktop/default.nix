{
  lib,
  pkgs,
  ...
}: {
  imports = [
    ../nixos.nix
    ../../modules/nixos/system/secure-boot.nix
    ../../modules/nixos/system/tuned-kernel.nix
    ../../modules/nixos/nix/attic-client.nix
    ../../modules/nixos/networking/trusted-ssh-ingress.nix
    ../../modules/nixos/services/pipewire.nix
    ../../modules/nixos/services/smartd.nix
    ../../modules/nixos/system/zswap.nix
    ../../modules/nixos/desktop/fonts.nix
    ../../modules/nixos/desktop/plasma.nix
    ../../modules/nixos/desktop/system-disks.nix
  ];

  time.timeZone = lib.mkDefault "Europe/Amsterdam";
  console.keyMap = "colemak";
  nix.daemonCPUSchedPolicy = "idle";
  networking.networkmanager.enable = true;
  boot.extraModprobeConfig = ''
    options cfg80211 ieee80211_regdom=NL
  '';

  # Scrubs each btrfs device once, not once per subvolume mount.
  services.btrfs.autoScrub.enable = true;

  # Let WinBox find MikroTik devices on every network.
  networking.firewall = {
    allowedUDPPorts = [5678 20561];
    allowedUDPPortRanges = [
      {
        from = 40000;
        to = 50000;
      }
    ];
  };

  services.xserver.xkb = {
    layout = "us,us";
    variant = "colemak,";
    options = "grp:win_space_toggle";
  };

  hardware.graphics.enable = true;

  services.kmscon = {
    enable = true;
    config = {
      hwaccel = true;
      font-name = "JetBrainsMono Nerd Font";
      xkb-layout = "us";
      xkb-variant = "colemak";
    };
  };

  boot.plymouth.enable = true;
  boot.consoleLogLevel = 3;
  boot.kernelParams = [
    "quiet"
    "rd.udev.log_level=3"
  ];
  boot.loader.timeout = 0;

  services.earlyoom = {
    enable = true;
    freeMemThreshold = 2;
    freeSwapThreshold = 2;
    enableNotifications = true;
  };

  programs.nix-ld.enable = true;

  # Games.
  environment.systemPackages = [pkgs.protonplus];
  # Wine and Proton synchronization support.
  boot.kernelModules = ["ntsync"];
  environment.sessionVariables = {
    PROTON_ENABLE_WAYLAND = "1";
    PROTON_ENABLE_HDR = "1";
  };
  programs.gamemode.enable = true;
  programs.steam.enable = true;

  programs.ssh = {
    startAgent = true;
    enableAskPassword = true;
  };

  programs.obs-studio = {
    enable = true;
    enableVirtualCamera = true;
    plugins = [pkgs.obs-studio-plugins.obs-pipewire-audio-capture];
  };

  services.pcscd.enable = true;
  services.smartd.notifications.systembus-notify.enable = true;
}
