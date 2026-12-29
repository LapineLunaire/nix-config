# Install Camellya or Kafka

This guide installs NixOS on Camellya or Kafka, on a new disk with LUKS encryption and btrfs. To repair an existing installation, follow [Recover Camellya or Kafka](recover-desktop-profile.md) instead.

## Before you start

- Boot an x86_64 NixOS installer in UEFI mode, with Secure Boot enforcement turned off.
- Connect the installer to the network.
- Run all commands as root in Bash.
- Replace `<repo>` with the repository's clone URL.
- Set `host` to `camellya` or `kafka`. The commands use it.

The two hosts differ in these values:

| | Camellya | Kafka |
|---|---|---|
| `host` | `camellya` | `kafka` |
| EFI partition end (`efi_end`) | `2GiB` | `1GiB` |
| Btrfs label | `CAMELLYA` | `KAFKA` |
| Kernel CPU target | Zen 5 | Tiger Lake |
| Swap file `/persist/swapfile` | 16 GiB | 32 GiB |
| Host secrets file | `hosts/camellya/secrets.yaml` | none |

The kernel is built for the CPU set in `host.kernel.cpu`. To install on other hardware, first review `hosts/<host>/default.nix` and `hardware-configuration.nix`. On Camellya, also review `displays.nix`.

NixOS creates the swap file at the first boot. Its size comes from `host.swapFileSize` in `hosts/<host>/default.nix`. Kafka installs to a 256 GB internal SSD.

## 1. Partition and encrypt the disk

**Warning: these commands erase the selected disk.**

The `lsblk` and `ls` commands list the disks. Set `disk` to the internal SSD, which you can tell by its model and serial number. Keep the LUKS passphrase that you choose: you need it for recovery.

```sh
host=camellya # or kafka
efi_end=2GiB  # 1GiB on Kafka
lsblk -o NAME,SIZE,MODEL,SERIAL,FSTYPE,PARTLABEL,MOUNTPOINTS
ls /dev/disk/by-id/nvme-*
disk=/dev/disk/by-id/<disk>
parted $disk -- mklabel gpt
parted $disk -- mkpart $host-efi fat32 1MiB $efi_end
parted $disk -- set 1 esp on
parted $disk -- mkpart $host-crypt $efi_end 100%
udevadm settle
mkfs.vfat -F32 /dev/disk/by-partlabel/$host-efi

cryptsetup luksFormat --type luks2 /dev/disk/by-partlabel/$host-crypt
cryptsetup open /dev/disk/by-partlabel/$host-crypt cryptroot
mkfs.btrfs -L ${host^^} /dev/mapper/cryptroot
mkdir -p /mnt
mount -o subvolid=5 /dev/mapper/cryptroot /mnt
btrfs subvolume create /mnt/@nix
btrfs subvolume create /mnt/@persist
btrfs subvolume create /mnt/@home
umount /mnt
```

`${host^^}` is the host name in capitals: `CAMELLYA` or `KAFKA`.

Keep the partition and subvolume names as shown. The hardware configuration mounts the file systems by these names. GPT partition names can have 36 characters, so they include the host name. FAT volume labels can have only 11, so the configuration does not use them.

## 2. Mount the file systems

These commands use `host` from step 1. If you open a new shell, set `host` again.

```sh
mount -t tmpfs -o size=2G,mode=755 none /mnt
mkdir -p /mnt/{boot,nix,persist,home}
mount -o umask=0077 /dev/disk/by-partlabel/$host-efi /mnt/boot
mount -o subvol=@nix,compress=zstd:3,noatime /dev/mapper/cryptroot /mnt/nix
mount -o subvol=@persist,compress=zstd:3,noatime,nosuid,nodev /dev/mapper/cryptroot /mnt/persist
mount -o subvol=@home,compress=zstd:3,noatime,nosuid,nodev /dev/mapper/cryptroot /mnt/home
```

## 3. Clone the repository

```sh
git clone <repo> /mnt/persist/nix-config
cd /mnt/persist/nix-config
```

## 4. Prepare identity and signing keys

1. [Restore the SSH host key and the age key, and complete the secrets](keys.md#desktop-identity-and-secrets). Creating the user needs the password hash from SOPS, so do this before you install.
2. [Restore or create the Secure Boot keys, and bind-mount the persisted `/var/lib`](secure-boot.md#prepare-signing-keys-in-the-installer). Use the host name as `<hostname>`. Lanzaboote needs this mount during installation, also when you restore the keys.

## 5. Install and reboot

On Camellya, run:

```sh
nixos-install --no-root-passwd --flake /mnt/persist/nix-config#camellya
```

Kafka has only 16 GiB of RAM. Its install command limits the build jobs to the same numbers as `hosts/kafka/default.nix`, and keeps temporary build files on disk instead of in the installer's memory:

```sh
install -d -m 0700 /mnt/nix/install-tmp
TMPDIR=/mnt/nix/install-tmp nixos-install --no-root-passwd --no-channel-copy \
  --max-jobs 2 --cores 4 --flake /mnt/persist/nix-config#kafka
rm -rf /mnt/nix/install-tmp
```

Then, on both hosts, run:

```sh
chown -R 1000:100 /mnt/persist/nix-config
cd /
umount -R /mnt
cryptsetup close cryptroot
reboot
```

The checkout now belongs to `carmilla:users` (UID 1000, GID 100). Root cannot log in with a password or over SSH.

The installation signs the boot entries. Keep Secure Boot enforcement off until you enroll the signing keys. At the first boot, unlock the disk with the LUKS passphrase. The passphrase prompt and the console use the Colemak layout. Plasma also offers the US layout.

Log in at the console as `carmilla`, with the password whose hash you stored in SOPS. On Kafka, connect to the Wi-Fi again.

## 6. After the first boot

1. [Enroll and verify the Secure Boot keys](secure-boot.md#enroll-the-signing-keys).
2. [Enroll TPM2 with a PIN](secure-boot.md#enroll-tpm2). Use `/dev/disk/by-partlabel/camellya-crypt` or `/dev/disk/by-partlabel/kafka-crypt`.
3. Restore the [YubiKey SSH and Git signing identity](keys.md#yubikey-ssh-and-git-signing).
4. [Set up T3 Code](t3-code.md#setup).
5. On Kafka, check the built-in display, Wi-Fi, audio, brightness keys, and suspend and resume before you rely on the laptop.

Kafka accepts SSH and T3 Code connections from the trusted subnets only through the NetworkManager connections listed in `hosts/kafka/trusted-connections.nix`. These are the home Wi-Fi and the WireGuard VPN. A connection that you create again gets a new UUID. Find the UUID with `nmcli -t -f UUID,TYPE connection show`, and update the list.

For later switches, run `nh os switch .` in `/persist/nix-config`. See [Quick start](../README.md#quick-start).

## Check disk usage

```sh
doas btrfs filesystem usage /nix
```
