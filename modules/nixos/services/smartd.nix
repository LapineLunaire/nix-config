{
  config,
  lib,
  pkgs,
  ...
}: {
  imports = [../../shared/host.nix];

  services.smartd.enable = true;
  services.smartd.notifications.mail = lib.mkIf config.programs.msmtp.enable {
    enable = true;
    sender = config.host.smtp.user;
    recipient = config.host.alertEmail;
  };
  environment.systemPackages = [pkgs.smartmontools];
}
