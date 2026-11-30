{
  config,
  mail,
  net,
  web,
  ...
}: {
  microvm = {
    vcpu = 1;
    mem = 768;
    initialBalloonMem = 256;
  };

  # Icon fetches and SMTP.
  microvmGuest.egress = [
    {
      proto = "tcp";
      ports = [80 443 587];
    }
  ];

  sops.defaultSopsFile = ./secrets.yaml;
  sops.secrets."vaultwarden-db-password".sopsFile = ./database.yaml;
  sops.secrets."vaultwarden-admin-token" = {};
  sops.secrets."vaultwarden-smtp-password" = {
    sopsFile = ../../smtp.yaml;
    key = "smtp-password";
  };

  sops.templates."vaultwarden.env" = {
    restartUnits = ["vaultwarden.service"];
    content = let
      inherit (mail) smtp;
    in ''
      ADMIN_TOKEN=${config.sops.placeholder."vaultwarden-admin-token"}
      DATABASE_URL=postgresql://vaultwarden:${config.sops.placeholder."vaultwarden-db-password"}@${net.vmAddress.postgres}/vaultwarden
      SMTP_HOST=${smtp.host}
      SMTP_PORT=${smtp.port}
      SMTP_SECURITY=starttls
      SMTP_FROM=${smtp.user}
      SMTP_FROM_NAME=Vaultwarden
      SMTP_USERNAME=${smtp.user}
      SMTP_PASSWORD=${config.sops.placeholder."vaultwarden-smtp-password"}
    '';
  };

  services.vaultwarden = {
    enable = true;
    dbBackend = "postgresql";
    environmentFile = config.sops.templates."vaultwarden.env".path;
    config = {
      DOMAIN = web.origin.vaultwarden;
      ROCKET_ADDRESS = net.vmAddress.vaultwarden;
      ROCKET_PORT = web.endpoints.vaultwarden.port;
      SIGNUPS_ALLOWED = false;
    };
  };
}
