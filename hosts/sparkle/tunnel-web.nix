# The WireGuard tunnel that carries public web requests from Sparxie to the proxy guest.
{
  prefixLength = "31";
  proxyAddress = "10.73.212.0";
  sparxieAddress = "10.73.212.1";
  proxyPublicKey = "U+WlnAjGuAKGhc5Ln7RcGAKCen0aqi+zLYwMjtzqaxE=";
  sparxiePublicKey = "91IsqrE6VCkN/KiqPN5Qn/2FIDdsYceKoI8viof4tjQ=";
  # Both private keys and the preshared key.
  sopsFile = ./tunnel-web.yaml;
  # The proxy guest serves Sparxie on this port inside the tunnel.
  port = 9000;
}
