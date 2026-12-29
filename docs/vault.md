# Vault pool setup and recovery

This guide sets up, restores, and recovers the ZFS pool of Sparkle's vault guest. Run all commands in the vault guest's root console.

The vault guest imports its own pool through the SAS HBA that Sparkle passes through to it. The host's Borg backups do not include this pool.

## Set up or restore the datasets

Create or restore the pool inside the guest, with these settings:

- The encryption root is `vault`, with `keylocation=prompt`. The passphrase is stored in `vault-zfs-key`. Also keep the passphrase outside SOPS. The unlock service changes the key location only while it loads the key.
- The root dataset and all its children use `mountpoint=none`. The configured mounts set the paths.
- The datasets are `vault/carmilla`, `vault/misc`, `vault/misc/library`, and `vault/torrents`.

Then follow these steps:

1. NFS and Samba mount the datasets when they start. Load the key, start both services, and check that all four datasets are separate mounts:

   ```sh
   systemctl restart vault-unlock
   systemctl start nfs-server samba-smbd
   findmnt -t zfs
   ```

2. Only on new datasets, set the owners. On restored datasets, keep the restored owners and ACLs.

   ```sh
   chown carmilla:users /vault/carmilla /vault/misc /vault/misc/library
   chown 3000:3000 /vault/torrents
   ```

3. Turn on automatic snapshots, and check the setting on each dataset:

   ```sh
   zfs set com.sun:auto-snapshot=true vault/carmilla vault/misc vault/torrents
   zfs get -r com.sun:auto-snapshot vault
   ```

   `vault/misc/library` takes the snapshot setting from `vault/misc`, unless it has its own. The check shows each dataset's value and where the value comes from.

4. For a new Samba account, run `smbpasswd -a carmilla`.

## Snapshots and access

- ZFS keeps 4 frequent, 24 hourly, 7 daily, 4 weekly, and 3 monthly snapshots. They stay on this pool.
- The read-only NFS exports map all users to UID 1000 and GID 100.
- The writable torrents export maps all users to 3000:3000, so that ID must be able to write the existing torrent content.
- On the `carmilla` and `misc` shares, Samba accesses all files as `carmilla:users`.
- The read-only `torrents` share uses the permissions of the user who logs in, so `carmilla` needs read access to the torrent content.
- ZED mails pool faults on the vault guest, Sparkle, and Sparxie to `carmilla@lunaire.eu`.

## Recovery

If the vault guest cannot import or unlock its pool by itself, import and unlock it from the guest's root console. This happens, for example, when its SOPS key is lost. If `zpool list vault` already shows the pool, skip `zpool import`.

```sh
zpool import -N vault
zfs load-key vault
systemctl restart vault-unlock
systemctl start nfs-server samba-smbd
```

If another machine still has the pool imported, shut that machine down or export the pool there before you import it. Check the guest mounts and the application state before you use the services again.
