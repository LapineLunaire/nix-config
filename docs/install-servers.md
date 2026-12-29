# Install Sparkle or Sparxie

This guide installs NixOS on Sparkle or Sparxie, on a new disk with ZFS. To repair an existing installation, follow [Recover Sparkle or Sparxie](recover-servers.md) instead.

## Before you start

- Use a UEFI NixOS installer for the host's architecture. Its ZFS version must not be newer than 2.4, the version the hosts run.
- On Sparkle, turn off Secure Boot enforcement before you boot the installer, because the installer is not signed.
- Run all commands as root in Bash.
- Replace every `<placeholder>`. `<repo>` is the repository's clone URL, and `<hostname>` is `sparkle` or `sparxie`.

## 1. Partition the disk and create datasets

**Warning: partitioning and formatting erase the selected disk.**

The examples use the disk `/dev/nvme0n1`. Replace it with the actual disk. For `/dev/sda`, the partitions are `/dev/sda1` and `/dev/sda2`.

```sh
lsblk
parted /dev/nvme0n1 -- mklabel gpt
parted /dev/nvme0n1 -- mkpart ESP fat32 1MiB 1GiB
parted /dev/nvme0n1 -- set 1 esp on
parted /dev/nvme0n1 -- mkpart primary 1GiB 100%
mkfs.vfat -F32 /dev/nvme0n1p1

zpool create -o ashift=12 -o autotrim=on \
  -O atime=off -O acltype=posixacl -O xattr=sa -O dnodesize=auto \
  -O normalization=formD -O compression=zstd \
  -O encryption=on -O keylocation=prompt -O keyformat=passphrase \
  -O mountpoint=none \
  <hostname> /dev/disk/by-id/<disk>-part2

zfs create <hostname>/nix
zfs create <hostname>/persist
zfs create <hostname>/home
zfs set com.sun:auto-snapshot=true <hostname>/persist <hostname>/home
```

Change the commands in these cases:

- Sparxie's pool is not encrypted. Leave out the `encryption`, `keylocation`, and `keyformat` properties.
- For a mirror, partition both disks. Replace the last device with `mirror /dev/disk/by-id/<disk1>-part2 /dev/disk/by-id/<disk2>-part2`. The EFI partition is not mirrored.
- Each system needs its own `networking.hostId`, different from every other system's, including the vault guest's. To make a new one, run `head -c4 /dev/urandom | od -An -tx4 | tr -d ' '`.

ZFS takes automatic snapshots of `/persist` and `/home`, and keeps 4 frequent, 24 hourly, 7 daily, 4 weekly, and 3 monthly snapshots. The snapshots stay on the same pool. [Borg backups](guests.md#borg-backup-and-recovery) cover `/persist` separately.

## 2. Mount and configure hardware

```sh
mount -t tmpfs -o size=2G,mode=755 none /mnt
mkdir -p /mnt/{boot,nix,persist,home}
mount -o umask=0077 /dev/nvme0n1p1 /mnt/boot
mount -t zfs -o zfsutil <hostname>/nix /mnt/nix
mount -t zfs -o zfsutil <hostname>/persist /mnt/persist
mount -t zfs -o zfsutil <hostname>/home /mnt/home
git clone <repo> /mnt/persist/nix-config
cd /mnt/persist/nix-config
blkid /dev/nvme0n1p1
```

Forgejo runs on Sparkle, so it is not available while Sparkle is down. Keep a mirror or a local clone for recovery. If you clone from one, point `origin` back to the main repository before nightly upgrades start:

- On Sparkle, `origin` is Forgejo.
- On Sparxie, `origin` is the GitHub mirror `https://github.com/LapineLunaire/nix-config`, because Sparxie cannot reach Forgejo.

Then edit the configuration for this hardware:

- In `hosts/<hostname>/hardware-configuration.nix`, set the EFI UUID that `blkid` printed. Change the dataset names only if the pool name is not the host name. Keep `neededForBoot` on `/persist`, and keep the mount options.
- If you made a new host ID, set `networking.hostId` in `hosts/<hostname>/default.nix`.

On new Sparkle hardware, also do the following:

- Check `host.kernel.cpu` in `hosts/sparkle/default.nix`.
- Check the PCI addresses that the guests pass through, and `max_phys_bits` in the vault and homeassistant guests.
- After you [restore the host's age key](keys.md#server-identity-and-state), update the network card MAC addresses in `hosts/sparkle/secrets.yaml`. They are the values `network/ipmi0-mac`, `network/sfp0-mac`, and `network/sfp1-mac`.

On a new Sparxie VPS, update `hosts/sparxie/wan-net.nix`, and the interface name and gateways in `hosts/sparxie/default.nix`.

## 3. Prepare identity and signing keys

1. [Restore the host identity, the secrets, and the guest state](keys.md#server-identity-and-state).
2. On Sparkle, [restore or create the Secure Boot keys, and bind-mount the persisted `/var/lib`](secure-boot.md#prepare-signing-keys-in-the-installer) before you install. Sparxie uses systemd-boot without Secure Boot.

## 4. Install and export the pool

```sh
nixos-install --no-root-passwd --flake /mnt/persist/nix-config#<hostname>
rm -f /mnt/persist/var/lib/systemd/timers/stamp-nixos-upgrade.timer \
  /mnt/persist/var/lib/systemd/timers/stamp-borgbackup-job-hetzner.timer
cd /
umount -R /mnt
zpool export <hostname>
```

- The checkout belongs to root, because root runs the upgrade checks in it.
- Root cannot log in with a password or over SSH.
- The host does not force the import of its root pool, so export the pool before you reboot.
- Removing the timer stamps stops a recovered host from running a missed upgrade or backup right after it boots. The next scheduled runs still happen.

## 5. Push your changes before 04:00 UTC

The nightly upgrade at 04:00 UTC resets the checkout to `origin/main`. Unless you push your hardware, host ID, and SOPS changes before then, the upgrade undoes them.

1. Copy the changes to Camellya, Kafka, or Silverwolf, where commit signing is set up.
2. Sign the commit with a key listed in `allowedSigners` in `modules/nixos/nix/auto-update.nix`.
3. Push it to `main`.

## 6. Reboot

Run `reboot`.

Sparkle asks for the pool passphrase at every boot. Keep that passphrase outside SOPS. After Sparkle boots:

1. [Enroll and verify the Secure Boot keys](secure-boot.md#enroll-the-signing-keys).
2. [Prepare the vault pool](vault.md).

Sparxie needs no key enrollment.
