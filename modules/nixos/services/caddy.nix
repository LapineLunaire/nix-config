{
  config,
  lib,
  pkgs,
  mail,
  ...
}: {
  options.caddy.securityHeaders = lib.mkOption {
    type = lib.types.str;
    readOnly = true;
    default = ''
      header {
        Strict-Transport-Security "max-age=31536000; includeSubDomains"
        X-Content-Type-Options "nosniff"
        Referrer-Policy "strict-origin-when-cross-origin"
        >Set-Cookie ^(.*)$ "$1; Secure"
        -Server
      }
    '';
    description = "Security headers shared by Caddy virtual hosts, which must be HTTPS-only.";
  };

  options.caddy.tlsDns = lib.mkOption {
    type = lib.types.str;
    readOnly = true;
    default = ''
      tls {
        dns cloudflare {env.CF_API_TOKEN}
      }
    '';
    description = "Cloudflare DNS challenge settings shared by Caddy virtual hosts.";
  };

  config = let
    tokenSecret = config.host.dnsApiTokenSecret;
  in {
    networking.firewall.allowedTCPPorts = [
      80
      443
    ];
    networking.firewall.allowedUDPPorts = [443];

    services.caddy.enable = true;

    # The update workflow sets the version in caddy-plugin.json to the plugin's newest release and the hash to match.
    services.caddy.package = let
      plugin = lib.importJSON ./caddy-plugin.json;
    in
      pkgs.caddy.withPlugins {
        plugins = ["github.com/caddy-dns/cloudflare@${plugin.version}"];
        inherit (plugin) hash;
      };

    sops.secrets.${tokenSecret} = {};
    sops.templates."caddy-dns-api-token.env" = {
      restartUnits = ["caddy.service"];
      content = ''
        CF_API_TOKEN=${config.sops.placeholder.${tokenSecret}}
      '';
      owner = "caddy";
    };
    services.caddy.environmentFile = config.sops.templates."caddy-dns-api-token.env".path;

    services.caddy.email = mail.acmeEmail;
    # Anyone who can reach the admin API can read the configuration and load one that serves Caddy's environment, including the DNS token.
    # Only the caddy user can open this socket, and reloads find it in the new configuration.
    systemd.services.caddy.serviceConfig.RuntimeDirectory = "caddy";
    services.caddy.globalConfig = ''
      admin unix//run/caddy/admin.sock|0600
      key_type p384
      cert_issuer acme {
        dir https://acme-v02.api.letsencrypt.org/directory
        profile shortlived
      }
    '';
  };
}
