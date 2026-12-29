# Recover Sparkle or Sparxie

This guide repairs Sparkle or Sparxie. It covers two cases: the root pool still exists, or you restore it from Borg onto new storage. To install a new server, follow [Install Sparkle or Sparxie](install-servers.md) instead.

## Before you start

- Use a UEFI NixOS installer with ZFS 2.4, the version the hosts run. `zfs version` shows the version.
  - An older ZFS may refuse to import the existing pool for writing.
  - A newer ZFS can create pools with features that the hosts do not have.
- Do not run `zpool upgrade` during recovery.
- On Sparkle, turn off Secure Boot enforcement before you boot the installer, because the installer is not signed.
- Run all commands as root in Bash.
- Replace every `<placeholder>`. `<hostname>` is `sparkle` or `sparxie`.
- Get the Borg credentials and any missing SOPS values from the password manager. On a configured host, use the [Borg helper](guests.md#borg-backup-and-recovery). In an installer, pass the credentials to Borg yourself, as shown in [Restore from Borg onto new storage](#restore-from-borg-onto-new-storage).

## Recover an existing pool

**Do not partition or format. That would erase the existing pool.**

1. Import the pool, and on Sparkle unlock it:

   ```sh
   zpool import -N <hostname>
   zfs load-key <hostname> # Sparkle only
   ```

   The installer has a different host ID, so the import fails if the original host did not export the pool. In that case, first make sure that no other system has the pool imported. Then use `zpool import -f -N <hostname>`.

2. [Mount the existing datasets](install-servers.md#2-mount-and-configure-hardware). If the checkout still exists, do not clone it again.
3. Change into the existing checkout at `/mnt/persist/nix-config`.
4. If needed, [restore the identity and state](keys.md#server-identity-and-state).
5. On Sparkle, [prepare the signing keys and the bind mount](secure-boot.md#prepare-signing-keys-in-the-installer).
6. [Install again, remove the timer stamps, and export the pool](install-servers.md#4-install-and-export-the-pool).

## Restore from Borg onto new storage

1. [Create the storage](install-servers.md#1-partition-the-disk-and-create-datasets), and run the [mount commands](install-servers.md#2-mount-and-configure-hardware). Clone the repository from Forgejo or a recovery mirror to `/tmp/nix-config`, not to `/mnt/persist/nix-config`.
2. Put the Borg passphrase, the SSH private key, and the pinned SSH known-hosts entries in files that root owns, with mode `0600`.
3. Open a shell with the checkout's Borg version, and check that Borg can list the archives. Change the file paths to match where you put the credentials:

   ```sh
   nix --extra-experimental-features 'nix-command flakes' shell --inputs-from /tmp/nix-config nixpkgs#borgbackup
   export BORG_REPO='<repository-url>'
   export BORG_PASSCOMMAND='cat /run/borg-passphrase'
   export BORG_RSH='ssh -i /run/borg-ssh-key -o StrictHostKeyChecking=yes -o UserKnownHostsFile=/run/borg-known-hosts'
   borg list
   ```

4. Restore the archive into the mounted `/persist` dataset. `--strip-components 2` removes the `mnt/borg-snapshot/` prefix of the archive's paths:

   ```sh
   cd /mnt/persist
   borg extract --numeric-ids --strip-components 2 ::<archive> mnt/borg-snapshot
   cd /mnt/persist/nix-config
   ```

5. The restored checkout has the old hardware identifiers. Repeat the UUID, dataset, and host ID changes from [Mount and configure hardware](install-servers.md#2-mount-and-configure-hardware).
6. [Restore the identity and state](keys.md#server-identity-and-state).
7. On Sparkle, [prepare the signing keys](secure-boot.md#prepare-signing-keys-in-the-installer).
8. [Install and export the pool](install-servers.md#4-install-and-export-the-pool).

Borg does not back up `/home`. Restore it from another copy if one exists.

After Sparkle boots, [restore the vault pool](vault.md#recovery).

## After recovery

1. On Sparkle, turn Secure Boot enforcement on again, and [verify it](secure-boot.md#enroll-the-signing-keys).
2. If the vault pool has problems, follow [vault recovery](vault.md#recovery).
3. Check the guest mounts and the application state before you use the services again.

If another machine still has a pool imported, shut that machine down or export the pool there before you import it.
