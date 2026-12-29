# Secure Boot and TPM2

This guide sets up Secure Boot and TPM2 disk unlock. Camellya, Kafka, and Sparkle use Lanzaboote for Secure Boot. Sparxie uses systemd-boot without Secure Boot.

The steps happen in this order:

1. In the installer, restore or create the signing keys.
2. On the installed system, enroll the keys in the firmware, and turn on enforcement.
3. On Camellya and Kafka, enroll TPM2 to unlock the disk.

## Prepare signing keys in the installer

Run these commands as root in Bash, in the installer's checkout at `/mnt/persist/nix-config`.

1. Either restore `/var/lib/sbctl` into `/mnt/persist/var/lib/sbctl`, or create new keys in step 3.
2. Bind-mount the persisted `/var/lib` into the target system. Always do this, because Lanzaboote needs `/var/lib/sbctl` during installation:

   ```sh
   install -d -m 0700 /mnt/persist/var/lib/sbctl
   mkdir -p /mnt/var/lib
   mount --bind /mnt/persist/var/lib /mnt/var/lib
   ```

3. Only if you need new keys, create them in the persisted directory. Replace `<hostname>` with `camellya`, `kafka`, or `sparkle` to use the sbctl package pinned for that host. The temporary configuration file sets [sbctl's `keydir` and `guid`](https://github.com/Foxboron/sbctl/blob/0.18/docs/sbctl.conf.5.txt):

   ```sh
   cat > /tmp/sbctl-install.yaml <<'EOF'
   keydir: /mnt/persist/var/lib/sbctl/keys
   guid: /mnt/persist/var/lib/sbctl/GUID
   EOF
   nix --extra-experimental-features 'nix-command flakes' shell '.#nixosConfigurations.<hostname>.pkgs.sbctl' \
     -c sbctl --config /tmp/sbctl-install.yaml create-keys
   ```

Keep Secure Boot enforcement off until you enroll the signing keys. Then go back to the guide you came from:

- [Install Camellya or Kafka](install-desktop-profile.md#5-install-and-reboot)
- [Install Sparkle or Sparxie](install-servers.md#4-install-and-export-the-pool)
- [Recovery guides](install.md)

## Enroll the signing keys

If the restored keys are already enrolled, skip step 1 and the `enroll-keys` command.

1. For new signing keys, put the firmware in Setup Mode, and keep its `dbx`. The [Lanzaboote firmware guide](https://nix-community.github.io/lanzaboote/getting-started/enable-secure-boot.html) describes how.
2. Boot the installed system.
3. Check the status, and enroll the keys:

   ```sh
   doas sbctl status
   doas sbctl verify
   doas sbctl enroll-keys --microsoft
   ```

   `sbctl verify` lists Lanzaboote's `kernel-*.efi` files under `EFI/nixos` as unsigned. This is expected.

4. Turn on enforcement in the firmware, and reboot.
5. Check that `bootctl status` shows Secure Boot as `enabled (user)` or `enabled (deployed)`.

Sparkle unlocks with its ZFS pool passphrase at boot, so it needs no TPM2 enrollment.

## Enroll TPM2

Do this only after Secure Boot verifies. The commands use Camellya's disk. On Kafka, replace `camellya-crypt` with `kafka-crypt`.

1. Test the LUKS recovery passphrase, then enroll TPM2 with a PIN:

   ```sh
   doas cryptsetup open --test-passphrase /dev/disk/by-partlabel/camellya-crypt
   doas systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7+15:sha256=0000000000000000000000000000000000000000000000000000000000000000 --tpm2-with-pin=yes --wipe-slot=tpm2 /dev/disk/by-partlabel/camellya-crypt
   ```

2. Reboot, and check that the PIN prompt appears.
3. Keep the PIN and the recovery passphrase.

The enrollment replaces old TPM tokens and keeps the password slots. Rebuilds do not enroll LUKS tokens.

The token is bound to two PCRs. A PCR (platform configuration register) is a TPM value that records what happened during boot.

- PCR 7 records the Secure Boot state and the certificates that allowed the boot images. It does not measure the kernel, the initrd, or the kernel command line.
- PCR 15 must still have its initial zero value. The initrd changes it when it unlocks a volume. So if someone swaps in another volume and unlocks it with its own passphrase, this token can no longer unseal.

For more about enrollment, see `man systemd-cryptenroll` on the installed host.
