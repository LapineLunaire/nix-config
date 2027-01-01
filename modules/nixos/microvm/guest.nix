{
  config,
  lib,
  dmz,
  guestRegistry,
  net,
  web,
  ...
}: let
  name = config.networking.hostName;
  index = guestRegistry.${name}.index;
  inherit (net) nodeExporterPort;
  proxyAddress = net.vmAddress.proxy;
  monitoringAddress = net.vmAddress.monitoring;
  proxiedPorts = lib.optional (web.endpoints ? ${name}) web.endpoints.${name}.port;
in {
  imports = [
    ../../shared/host.nix
    ../../shared/nix-settings.nix
    ../system/security.nix
    ../system/zram.nix
    ../system/tmpfs-root.nix
    ../system/persistence.nix
    ../networking/firewall.nix
    ../services/openssh.nix
    ../programs/ghostty-terminfo.nix
  ];

  options.microvmGuest.egress = lib.mkOption {
    type = lib.types.listOf (lib.types.submodule {
      options = {
        proto = lib.mkOption {
          type = lib.types.enum ["tcp" "udp" "icmp"];
          description = "Protocol this flow uses. icmp takes no ports.";
        };
        ports = lib.mkOption {
          type = lib.types.listOf lib.types.port;
          default = [];
          description = "Destination ports; empty allows any port of this protocol.";
        };

        sourcePorts = lib.mkOption {
          type = lib.types.listOf lib.types.port;
          default = [];
          description = "Source ports; empty allows any source port.";
        };
        destinations = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [];
          description = "Destination addresses or prefixes. Empty excludes private networks; explicit destinations may include them.";
        };
      };
    });
    default = [];
    description = "Outbound flows allowed across the host bridge. Empty denies off-segment egress.";
  };

  config = {
    assertions = [
      {
        assertion = config.microvm.devices == [] || !config.microvm.balloon;
        message = "Guests with passthrough devices must disable microvm.balloon.";
      }
    ];
    host.tmpfs = {
      rootSize = "50%";
      tmpSize = "25%";
    };
    fileSystems = {
      "/" = {
        # Keep the root device name that microvm.nix uses instead of "none".
        device = lib.mkForce "rootfs";
        neededForBoot = true;
      };
      "/persist" = {
        neededForBoot = true;
        options = ["nosuid" "nodev"];
      };
    };

    nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";

    microvm = {
      hypervisor = "cloud-hypervisor";
      vcpu = lib.mkDefault 4;
      mem = lib.mkDefault 2048;
      vsock.cid = index;
      interfaces = [
        {
          type = "tap";
          id = name;
          # Preserve the decimal digits used as the hexadecimal MAC suffix.
          mac =
            if index >= 10 && index <= 99
            then "02:76:96:0e:fe:${toString index}"
            else throw "microVM index for ${name} must be between 10 and 99";
        }
      ];
      shares = [
        {
          tag = "state";
          source = "/persist/vms/${name}";
          mountPoint = "/persist";
          proto = "virtiofs";
        }
        {
          tag = "ro-store";
          source = "/nix/store";
          mountPoint = "/nix/.ro-store";
          proto = "virtiofs";
          readOnly = true;
        }
      ];
      writableStoreOverlay = "/nix/.rw-store";
      balloon = lib.mkDefault true;
      deflateOnOOM = true;
    };

    # The guest overlay cannot hardlink into the read-only host store.
    nix.settings.auto-optimise-store = lib.mkForce false;

    services.prometheus.exporters.node = {
      enable = true;
      port = nodeExporterPort;
    };

    services.openssh = {
      openFirewall = false;
      # Sparkle's console key logs in as root.
      settings.PermitRootLogin = lib.mkForce "prohibit-password";
    };
    microvm.vsock.ssh.enable = true;
    # Sparkle's SSH host public key, from /persist/etc/ssh/ssh_host_mldsa44_ed25519_key.pub.
    users.users.root.openssh.authorizedKeys.keys = ["ssh-mldsa44-ed25519 AAAAE3NzaC1tbGRzYTQ0LWVkMjU1MTkAAAVAL8qH889hAv45id+/advScCEU1rrbkqyP5Gwz6luLFatYTrXv2JBnzfpkme+ph0whl1RLwvAq/BZhtlNm0QZ9PM3IU8bZIj+IRi82kBgT1YmWouvODDMrVe620Icqnq6Awbh80KhUAoqzimOC72N0UvzLYq6QUmj3wm+8ROLsN/ZC43ngJMrd2R7qYu6phgTzcpjNM3oyUqHsDL71piWI3IMZ/ESvfvr7XXhU3vJ1nomh1+Rshpvx5daAopg0jWNRHzDAylhBx+rZzcrPlgE6xnBr7G0uE4cqxPdMBR0d2PYpARG4mobVjWzruU0+5ysTKujIDsZdSKZymEXgORn63sJ9HG02Iel4o+Pnuv1YigPigj9ipYurdI13Rc9z4MA7uqXKArochn0xilJCzO1KPr2b3IzawC54lcEz4HxkElITo4ngUHmMri4OktrBE1KRafZ2FFLR1aVQ7iaCcvQ0+psvWkshHoU28fCkOi8k6hv7kgvqI4zDTbosUighpt5eMXSg0dP1+IMeg+gowDTlAfgN4axuCbSRxSY0wNVYi+AePDNUGlUsgo4XShmJlKHkj9YVKZ4SyNjvoD1QwPWd8hhlblkXzDAIOf3zFry5DUhWwKh41m+Y5Ck1ceHm5PS9zUR9hArudlXHYILw3LWt9JV2nrDJw8ntn72s/rae+4s1TSgwIJHnPH8X7fsL9a8OgkDS/XFoyLZNFTTWXVMFeTpVYp+TMJuCKfDpRPBe2losL2nyqdJFgwljXtPGhD+i07siT28jvqZvYGlx4hlNC2m7rTVAzEs2Df/gVwyNflRHpFpDmpnXTCre1TmlQM9N/+nv6Rp1hgaU/YaRzWq/uMfZpkwPap6sTt6rCC6poWiXUQZeVR36D/VlgzcmWBQctOcshXzmMDD7lf4uIhe+klzXjv9/xe5qB7QWbQnHLvpNSRI0eCGsA4Xgidw6y4tWt6F4Sq7yI4PDs4Y+8fkcbRB8HCk5iXG5MB2B1RuBPgH1Db5XBRreejJye7J5wkeOFslXw0BnN2G9rYussoM1PshgKuHCEgkO8xoaERcaMrtAq08G5QtZE7TGA+8VX0RvgxxYTblip8ceEiXT/EJtkcEBl+CblxwDikHaTDq3lEGlzVq434i0QDcxY6ZtdO/ZUYLAqLoEdmqUIKnCZTz+w+2m4Nws1MMZBjbxxPR+c0ourZ4mQt5/WeXIIJv7kLwQumYZ9c+MapmXs3zmHKiMSe7Xn+7OF2HPR1P0RtReQqIVpqj++X58vTzXETebii86fFVYll483sddm+yydxr5qXvdkf1nWqPqWT9VGkfp+wuGykYc0PG5VK9Pxi/k08FLLhZfhnnXSdyFaLyj472HZq9zfn+VFqwHNqoLsA/kCkhqI/GbP8OdCtC13rWPedoCQGJuafdNcVx3Kx79zGsPay1Jjm18cg9HMquu8uGsrDCQfel4Bj56xvEYh6O2rnGTH3lTQlEyASHufpJ0+7gCW5BgqGAHPekm/IBWqAbKrOi1Kx7g7Z4WzrYhQJzuRoGrAzQ6BBdCo30/CimIhG2O1XK2Yboezju9fDUTAVU46Lna+N/dsCu2PceM/Fj03GTRNZnJ8rNM1dExcBIYJiEcpqxXS+4bGIdIqkJAqK8ItHbYDYYOI6DnfnAQ3ZUAYefhXJuQoLz06TVzxRcbtRKAHDXnJZ1mDi1XTSTLk4MZcbJx7ZObhkMN2WLW3FIgQZx7xJvH8sZvrbpcKFXpnWeGpMIAtzRXRjjYa5eNPmu3rd0i9Vsu3WNZ1k/ccLzvvMup"];

    networking.firewall.extraInputRules = lib.mkMerge [
      (lib.mkBefore ''
        ip saddr ${monitoringAddress} tcp dport ${toString nodeExporterPort} accept
      '')
      (lib.concatMapStrings (port: "ip saddr ${proxyAddress} tcp dport ${toString port} accept\n") proxiedPorts)
    ];
    networking.useDHCP = false;
    networking.interfaces.eth0.ipv4.addresses = [
      {
        address = net.vmAddress.${name};
        inherit (dmz) prefixLength;
      }
    ];
    # Guest networking requires eth0.
    networking.usePredictableInterfaceNames = false;
    networking.nameservers = [net.vmAddress.dns];
    networking.defaultGateway = {
      address = dmz.gateway;
      interface = "eth0";
    };

    # Follow the host clock through PTP over KVM; otherwise a guest sets its clock only at boot and drifts.
    boot.kernelModules = ["ptp_kvm"];
    services.chrony = {
      enable = true;
      servers = [];
      # The guest RTC is emulated, so trimming it has no effect.
      enableRTCTrimming = false;
      # The makestep line below replaces this. It steps the clock whenever it is off by more than a second, such as after
      # a paused guest resumes.
      makestep.enable = false;
      extraConfig = ''
        refclock PHC /dev/ptp_kvm poll 2
        makestep 1 -1
      '';
    };
    time.timeZone = "UTC";
    system.stateVersion = "26.11";
  };
}
