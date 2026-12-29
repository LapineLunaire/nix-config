{
  services.openssh = {
    enable = true;
    settings = {
      PermitRootLogin = "no";
      PasswordAuthentication = false;
      KbdInteractiveAuthentication = false;
      AuthenticationMethods = "publickey";
      # Hybrid post-quantum key exchange only. Clients without it, such as the ssh2 library in Uptime Kuma's SFTP monitors, cannot connect.
      KexAlgorithms = [
        "mlkem768x25519-sha256"
        "sntrup761x25519-sha512"
        "sntrup761x25519-sha512@openssh.com"
      ];
    };
    # Take login keys only from the configuration. Anything running as a user can add keys to their home, which persists.
    authorizedKeysInHomedir = false;
    # On Sparkle, this key also logs in to the guest consoles.
    hostKeys = [
      {
        path = "/etc/ssh/ssh_host_ed25519_key";
        type = "ed25519";
      }
    ];
  };
}
