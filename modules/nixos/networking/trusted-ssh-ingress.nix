{config, ...}: {
  imports = [../../shared/host.nix];

  # SSH is closed outside these rules, and only the nftables firewall reads extraInputRules.
  assertions = [
    {
      assertion = config.networking.firewall.enable && config.networking.firewall.backend == "nftables" && config.networking.nftables.enable;
      message = "Trusted SSH ingress needs the nftables firewall.";
    }
  ];

  services.openssh.openFirewall = false;
  networking.firewall.extraInputRules = ''
    ip saddr { ${config.host.trustedSubnetsNft} } tcp dport { ${config.host.trustedPortsNft} } accept
  '';
}
