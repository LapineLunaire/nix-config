{
  config,
  lib,
  pkgs,
  ...
}: {
  boot.initrd.availableKernelModules = [
    "xhci_pci"
    "thunderbolt"
    "nvme"
    "usb_storage"
    "sd_mod"
    "usbhid"
  ];
  boot.initrd.kernelModules = ["i915"];
  boot.kernelModules = ["kvm-intel"];

  # Use the enrolled TPM token; the LUKS passphrase remains available for recovery.
  # Unlocking a volume extends PCR 15. The TPM token needs PCR 15's initial value, so it cannot unseal once any volume is unlocked.
  boot.initrd.luks.devices.cryptroot = {
    device = "/dev/disk/by-partlabel/kafka-crypt";
    crypttabExtraOpts = ["tpm2-device=auto" "tpm2-measure-pcr=yes"];
    allowDiscards = true;
  };

  fileSystems = {
    "/nix" = {
      device = "/dev/mapper/cryptroot";
      fsType = "btrfs";
      options = ["subvol=@nix" "compress=zstd:3" "noatime"];
    };

    "/persist" = {
      device = "/dev/mapper/cryptroot";
      fsType = "btrfs";
      options = ["subvol=@persist" "compress=zstd:3" "noatime" "nosuid" "nodev"];
      neededForBoot = true;
    };

    "/home" = {
      device = "/dev/mapper/cryptroot";
      fsType = "btrfs";
      options = ["subvol=@home" "compress=zstd:3" "noatime" "nosuid" "nodev"];
    };

    "/boot" = {
      device = "/dev/disk/by-partlabel/kafka-efi";
      fsType = "vfat";
      options = ["umask=0077"];
    };
  };

  nixpkgs.hostPlatform = lib.mkDefault "x86_64-linux";
  hardware.enableRedistributableFirmware = lib.mkDefault true;
  hardware.cpu.intel.updateMicrocode = lib.mkDefault config.hardware.enableRedistributableFirmware;
  hardware.graphics.extraPackages = [pkgs.intel-media-driver];
}
