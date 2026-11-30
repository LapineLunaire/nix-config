{
  config,
  lib,
  pkgs,
  mail,
  net,
  web,
  ...
}: {
  imports = [
    # Git over SSH uses the system sshd; open it to trusted subnets.
    ../../../../modules/nixos/networking/trusted-ssh-ingress.nix
  ];

  # Also allow Uptime Kuma's SSH check.
  networking.firewall.extraInputRules = ''
    ip saddr ${net.vmAddress.uptime-kuma} tcp dport { ${lib.concatMapStringsSep ", " toString config.services.openssh.ports} } accept
  '';

  # Forgejo writes its users' Git keys to its own home, so sshd reads that file for this user only.
  services.openssh.extraConfig = lib.mkAfter ''
    Match User ${config.services.forgejo.user}
      AuthorizedKeysFile %h/.ssh/authorized_keys /etc/ssh/authorized_keys.d/%u
  '';

  microvm = {
    vcpu = 2;
    mem = 1536;
    initialBalloonMem = 256;
  };

  # Mirrors over SSH, HTTP and the git protocol, webhooks, and SMTP.
  microvmGuest.egress = [
    {
      proto = "tcp";
      ports = [22 80 443 587 9418];
    }
  ];

  services.forgejo = let
    inherit (mail) smtp;
  in {
    enable = true;
    package = pkgs.forgejo;
    secrets.mailer.PASSWD = config.sops.secrets."forgejo-smtp-password".path;
    database = {
      type = "postgres";
      host = net.vmAddress.postgres;
      passwordFile = config.sops.secrets."forgejo-db-password".path;
      createDatabase = false;
    };
    settings = {
      security = {
        REVERSE_PROXY_LIMIT = 1;
        REVERSE_PROXY_TRUSTED_PROXIES = net.vmAddress.proxy;
      };
      server = {
        DOMAIN = web.vhost.forgejo;
        ROOT_URL = "${web.origin.forgejo}/";
        HTTP_PORT = web.endpoints.forgejo.port;
        SSH_DOMAIN = "git-ssh.${web.domain}";
      };
      mailer = {
        ENABLED = true;
        SMTP_ADDR = smtp.host;
        SMTP_PORT = smtp.port;
        FROM = "Forgejo <${smtp.user}>";
        USER = smtp.user;
      };
      service = {
        DISABLE_REGISTRATION = true;
        ALLOW_ONLY_EXTERNAL_REGISTRATION = true;
      };
      actions = {
        ENABLED = true;
        DEFAULT_ACTIONS_URL = "github";
        ENDLESS_TASK_TIMEOUT = "6h";
      };
    };
  };

  sops.secrets."forgejo-db-password" = {
    sopsFile = ./database.yaml;
    restartUnits = ["forgejo.service"];
  };
  sops.secrets."forgejo-smtp-password" = {
    sopsFile = ../../smtp.yaml;
    key = "smtp-password";
    restartUnits = ["forgejo.service"];
  };
}
