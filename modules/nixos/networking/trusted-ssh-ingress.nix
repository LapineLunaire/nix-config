{config, ...}: {
  # SSH is closed outside these rules.
  services.openssh.openFirewall = false;
  networking.firewall.extraInputRules = ''
    ip saddr { ${config.host.trustedSubnetsNft} } tcp dport { ${config.host.trustedPortsNft} } accept
  '';
}
