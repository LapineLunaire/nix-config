{
  config,
  lib,
  pkgs,
  ...
}: {
  environment.persistence."/persist" = {
    hideMounts = true;
    directories =
      lib.optional config.networking.networkmanager.enable "/etc/NetworkManager/system-connections"
      ++ [
        "/var/lib"
        "/var/log"
        # Keeps root's shell history. Impermanence would create the persistent directory world-readable.
        {
          directory = "/root";
          mode = "0700";
        }
      ];
    files = [
      "/etc/machine-id"
      "/etc/ssh/ssh_host_ed25519_key"
      "/etc/ssh/ssh_host_ed25519_key.pub"
    ];
  };

  # sops-nix decrypts with both keys: the X25519 key derived from the SSH host key, and a hybrid post-quantum key
  # (ML-KEM-768 with X25519) that the host creates on its first activation.
  sops.age = {
    sshKeyPaths = ["/persist/etc/ssh/ssh_host_ed25519_key"];
    keyFile = "/persist/var/lib/sops-nix/key.txt";
    # Orders the key's creation before sops-nix installs secrets, including those needed for users.
    generateKey = true;
  };

  # sops-nix's own generator creates an X25519 key.
  system.activationScripts.generate-age-key.text = let
    keyFile = lib.escapeShellArg config.sops.age.keyFile;
  in
    lib.mkForce ''
      if [[ ! -f ${keyFile} ]]; then
        echo generating post-quantum age key...
        install -d -m 0700 "$(dirname ${keyFile})"
        ${pkgs.age}/bin/age-keygen -pq -o ${keyFile}
      fi
    '';
}
