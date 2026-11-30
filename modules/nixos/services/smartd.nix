{
  config,
  lib,
  pkgs,
  mail,
  ...
}: {
  services.smartd.enable = true;
  services.smartd.notifications.mail = lib.mkIf config.programs.msmtp.enable {
    enable = true;
    sender = mail.smtp.user;
    recipient = mail.alertEmail;
  };
  environment.systemPackages = [pkgs.smartmontools];
}
