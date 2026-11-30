{trustedSubnets, ...}: {
  systemd.network.links."10-steam-frame" = {
    matchConfig.Property = ["ID_VENDOR_ID=28de" "ID_MODEL_ID=2432"];
    linkConfig.Name = "wlframe";
  };

  # Allow Steam Frame discovery and streaming from the LAN and the headset's own link.
  # Steam's remotePlay.openFirewall would open these ports on every interface.
  networking.firewall.extraInputRules = ''
    ip saddr ${trustedSubnets.lan} tcp dport { 27036, 27037 } accept
    ip saddr ${trustedSubnets.lan} udp dport { 10400, 10401, 27031-27036 } accept
    iifname "wlframe" tcp dport { 27036, 27037 } accept
    iifname "wlframe" udp dport { 10400, 10401, 27031-27036 } accept
  '';
}
