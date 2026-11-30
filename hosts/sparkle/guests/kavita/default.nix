{
  config,
  net,
  web,
  ...
}: {
  microvm = {
    vcpu = 2;
    mem = 1536;
    initialBalloonMem = 512;
  };

  # Keep the absolute library paths recorded in Kavita's database.
  fileSystems."/media/library" = net.nfsMount {
    export = "/vault/misc/library";
    readOnly = true;
  };

  # Metadata fetches and SMTP.
  microvmGuest.egress = [
    {
      proto = "tcp";
      ports = [80 443 587];
    }
  ];

  sops.defaultSopsFile = ./secrets.yaml;
  sops.secrets."kavita-token-key".restartUnits = ["kavita.service"];

  services.kavita = {
    enable = true;
    # Fills the default TokenKey placeholder, @token_key@, when the service starts.
    credentials.token_key = config.sops.secrets."kavita-token-key".path;
    settings = {
      IpAddresses = net.vmAddress.kavita;
      Port = web.endpoints.kavita.port;
    };
  };
}
