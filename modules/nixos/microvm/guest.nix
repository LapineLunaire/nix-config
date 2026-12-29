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
    # Sparkle's SSH host public key.
    users.users.root.openssh.authorizedKeys.keys = ["ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMJ+Zb08V2BIx3TnFgha04A55Vo9d0ftNpNvnRgfO3Gk"];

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
