# Recover Camellya or Kafka

This guide repairs an existing installation of Camellya or Kafka. To install on a new disk, follow [Install Camellya or Kafka](install-desktop-profile.md) instead.

## TPM unlock fails

Unlock the disk with the LUKS passphrase. When Secure Boot verifies again, repeat the [TPM2 enrollment](secure-boot.md#enroll-tpm2).

## Reinstall from the installer

**Do not partition, format, or create subvolumes. That would erase the existing data.**

Boot an x86_64 NixOS installer in UEFI mode, with Secure Boot turned off for now. Run all commands as root in Bash.

Set `host` to `camellya` or `kafka`, and unlock the existing disk:

```sh
host=camellya # or kafka
cryptsetup open /dev/disk/by-partlabel/$host-crypt cryptroot
```

Then follow these steps:

1. [Mount the existing subvolumes](install-desktop-profile.md#2-mount-the-file-systems).
2. Change into the existing checkout at `/mnt/persist/nix-config`.
3. If needed, [restore the SSH host key, the age key, and the secrets](keys.md#desktop-identity-and-secrets). The original age key decrypts the existing secrets, so they need no new encryption.
4. [Restore the Secure Boot keys and bind-mount the persisted `/var/lib`](secure-boot.md#prepare-signing-keys-in-the-installer).
5. [Install and reboot](install-desktop-profile.md#5-install-and-reboot).
6. Turn Secure Boot enforcement on again, and [verify it](secure-boot.md#enroll-the-signing-keys).

## Lost age key

Create a new age key and update the SOPS files, as described in [Lost desktop age key](keys.md#lost-desktop-age-key).

The other desktop is a recipient of both shared files, so it can encrypt them again for the new key. Camellya also loses its host secrets, and you must create them again from the password manager. Kafka has no host secrets file.

## Keep backups for recovery

Persistence alone is not a backup. Keep secure copies of:

- `/home`
- the [`/persist` data](../modules/nixos/system/persistence.nix) that you need
- the SSH host key
- the [post-quantum age key](keys.md#how-hosts-decrypt-secrets)
- `/var/lib/sbctl`

Keep the secret values, the TPM PIN, and the LUKS recovery passphrase in the password manager.
