{
  config,
  trustedSubnets,
  ...
}: {
  # SSH is closed outside these rules.
  services.openssh.openFirewall = false;
  networking.firewall.extraInputRules = ''
    ip saddr { ${trustedSubnets.allNft} } tcp dport { ${config.host.trustedPortsNft} } accept
  '';
}
