{pkgs, ...}: {
  imports = [
    ./hardware-configuration.nix
    ./trusted-connections.nix
  ];

  networking.hostName = "kafka";

  # 16 GiB of RAM is not enough for parallel Nix builds.
  host.swapFileSize = 32;

  host.kernel = {
    packages = pkgs.linuxPackages_7_3;
    cpu = "tigerlake";
  };

  services.thermald.enable = true;
  hardware.bluetooth.enable = true;

  nix.settings = {
    max-jobs = 2;
    cores = 4;
  };

  system.stateVersion = "26.11";

  home-manager.users.carmilla = {
    home.stateVersion = "26.11";

    programs.plasma = {
      workspace.wallpaper = "${../../users/carmilla/wallpapers/__trailblazer_stelle_and_kafka_honkai_and_1_more_drawn_by_rafaelaaa__70a37251632a5d567b2ea3e907c27cfb.jpg}";
      kscreenlocker.appearance.wallpaper = "${../../users/carmilla/wallpapers/__kafka_silver_wolf_and_blade_honkai_and_1_more_drawn_by_eiryu33__33516ee718464cde3c995ff00a7f9275.png}";
    };
  };
}
