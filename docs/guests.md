# Guest operations and backups

This guide covers Sparkle's microVM guests: how to open a console, add a guest, run CI jobs, and back up and restore guest state.

## Console and restart

Run these commands on Sparkle:

```sh
doas microvm -s <name>
doas systemctl restart microvm@<name>
```

`microvm -s` opens a root shell in the guest over VSOCK. It logs in with Sparkle's SSH host key.

- A manual switch on Sparkle installs the new guest runners, but does not restart the guests.
- The nightly upgrade restarts the running guests that changed.
- The `deps` and `database` entries in `hosts/sparkle/guest-registry.nix` set the order in which guests start. They do not wait for the applications to be ready.

## Add a guest

1. Add the guest's directory under `hosts/sparkle/guests/`, and its entry in `hosts/sparkle/guest-registry.nix`. Give it an index from 10 to 99 that no other guest uses. **Do not change existing indices.** Each index sets the guest's IP address, VSOCK CID, and hexadecimal MAC suffix.
2. For a web backend, set `web` in the entry.
   - This also creates the DNS records and the firewall rules between proxy and the guest.
   - Proxy then serves a vhost for the backend that admits trusted clients and uptime-kuma.
   - For other callers or a custom vhost body, add an entry to `vmVhostOverrides` in `hosts/sparkle/guests/proxy/vhosts.nix`.
   - Declare `microvmGuest.egress`. Add any other incoming traffic to `hosts/sparkle/dmz-bridge.nix` and to the guest firewall. See [Network access](network.md).
3. For NFS, set `nfs = true` in the entry. Mount the export with `net.nfsMount` from `hosts/sparkle/guest-net.nix`, and add the export to the vault guest.
4. For a PostgreSQL database, set `database = true` in the entry. This does the following:
   - creates a database and a role with the guest's name on the postgres guest
   - starts the guest after postgres
   - allows the guest through both firewalls and `pg_hba.conf`
   - sets the role's password from `<name>-db-password` in `hosts/sparkle/guests/<name>/database.yaml`

   Add a creation rule for that file to `.sops.yaml`, with the guest, Sparkle, and postgres as recipients, and create the file. On the guest, declare the secret. Point the application at postgres, with the guest's name as the database and role.
5. Restore the guest's keys and state, or create its identity as root:

   ```sh
   mkdir -p /persist/vms/<name>/etc/ssh
   ssh-keygen -t mldsa44-ed25519 -N '' -f /persist/vms/<name>/etc/ssh/ssh_host_mldsa44_ed25519_key
   install -d -m 0700 /persist/vms/<name>/var/lib/sops-nix
   nix shell --inputs-from /persist/nix-config nixpkgs#age -c age-keygen -pq -o /persist/vms/<name>/var/lib/sops-nix/key.txt
   ```

   - For SOPS, add the recipient that `age-keygen` printed to `.sops.yaml` as `vm_<name>`, with a creation rule. Encrypt the secrets for both the guest and Sparkle.
   - Restore keys and state with their numeric owners.
   - Put disk images under `/persist/volumes/<name>`. **Never put them in a guest's writable share**, because root in the guest could redirect them to another guest's image. Sparkle creates each image directory as `microvm:kvm` with mode `0750`.
   - For the format of secret values, see [Secret value formats](secrets.md#secret-value-formats).
6. Stage the new files with `git add` before you evaluate or switch. A Git-backed flake leaves out untracked files.
7. Commit the guest, and sign the commit with a key listed in `allowedSigners` in `modules/nixos/nix/auto-update.nix`. Push it before the next nightly upgrade. The upgrade runs `git reset --hard` to `origin/main`, which also deletes staged files that are not committed.

## CI jobs

The ci-runner guest runs each `nixos` Forgejo Actions job in a new Docker container.

### Job image

[image.nix](../hosts/sparkle/guests/ci-runner/image.nix) builds the job image from the locked Nixpkgs. The image is part of Sparkle's build, so it needs no registry. Its tag, `localhost/nix-ci:current`, moves to each new image. The previous image then has no tag, and the runner's cleanup removes it.

### Runner registration

The runner does not register itself. Its UUID and its token come from one runner registration in Forgejo:

- The UUID is set in [the guest's configuration](../hosts/sparkle/guests/ci-runner/default.nix).
- The token is `forgejo-runner-token` in the guest's SOPS file.

If Forgejo loses that registration, for example after you restore an older database, register a new runner in Forgejo and replace both values.

### Resources

The runner takes one job at a time, so a job can use all 8 CPUs, 20 GiB of RAM, and the swap for large builds. Nix runs up to three builds at once. Update runs and validation runs each wait in a queue per branch.

### Isolation

- Each job has its own Nix store, database, checkout, and credentials. They are removed when the job ends.
- Nix runs without a daemon and without its build sandbox. Docker and the microVM isolate the builds instead.
- Builds run as unprivileged `nixbld` users. Root builders could create `/homeless-shelter`, and Nix without its sandbox then refuses to build.
- Jobs are not privileged, and they get no daemon sockets.
- The only mount from the guest into a job is a read-only netrc file with the [read-only cache token](secrets.md#attic-cache-token). With it, jobs download the paths that the image does not have, or build them.
- Signing and publishing credentials come from Forgejo workflow secrets.

### Cleanup and storage

Before each start, also after a crash, the runner service removes all containers, volumes, and unused networks, loads the image, and removes the old image that has no tag. So Docker in this guest must only run CI jobs.

- Docker uses a 192 GiB XFS disk.
- The guest has 32 GiB of disk swap, used after zram.
- The disk images are in `/persist/volumes/ci-runner`.
- To check the guest, run `systemctl status docker forgejo-runner-sparkle`.

The guest mounts the host's Nix store read-only at `/nix/.ro-store`, with a tmpfs upper layer at `/nix/.rw-store`. **Do not collect garbage inside the guest.** Overlay whiteouts can hide host paths that later generations need. The job stores live in the containers, not in this overlay.

## Borg backup and recovery

Sparkle and Sparxie back up a snapshot of `/persist`. They keep 7 daily, 4 weekly, and 3 monthly archives.

- Borg does not back up `/home` or the vault pool. `nixos-install` creates `/nix` again.
- Sparkle's backup leaves out `/persist/volumes/`, which holds the ci-runner Docker and swap images and the homeassistant Docker storage image. Home Assistant's bind-mounted `/config` stays in the backup.
- Borg keeps its security state and cache in `/var/lib/borgbackup/hetzner`. The backup leaves out the cache.

### Use the Borg helper

The `borg-job-hetzner` helper reads the repository, the passphrase, the SSH key, and the pinned host key from the SOPS secrets when it runs:

```sh
doas borg-job-hetzner list
doas borg-job-hetzner info ::<archive>
doas borg-job-hetzner check
```

### Create a repository

The backup job does not create repositories. To create a new one, run:

```sh
doas borg-job-hetzner init --encryption repokey-blake2
doas borg-job-hetzner key export :: ~/borg-key
```

The repository holds the only copy of its key. Store the exported key with the passphrase in the password manager. Then run `doas rm ~/borg-key`.

### Restore a guest

Preserve numeric owners when you restore. Extract into a separate directory, stop the affected guest, and then copy the state you need into `/persist`. Archive paths start with `mnt/borg-snapshot/`.

```sh
mkdir -p ~/borg-restore
cd ~/borg-restore
doas borg-job-hetzner extract --numeric-ids ::<archive> mnt/borg-snapshot/vms/<name>
doas systemctl stop microvm@<name>
doas rsync -aHAX --numeric-ids --checksum --delete mnt/borg-snapshot/vms/<name>/ /persist/vms/<name>/
doas systemctl start microvm@<name>
cd ~
doas rm -rf ~/borg-restore
```

- `--checksum` also replaces files whose size and modification time happen to match.
- `--delete` removes files that are not in the archive.

To recover a whole host, see [Recover Sparkle or Sparxie](recover-servers.md).

### Failures and checks

- The job fails on Borg warnings as well as on errors. Each failure mails the last 50 lines of the job log.
- Only a run that finishes creating, pruning, and compacting touches `/var/lib/borgbackup/hetzner/last-success`.
- At 12:00 UTC, `borgbackup-freshness` sends mail if that file is missing or more than 24 hours old.
- On the first day of each month, the job also runs `borg check --repository-only`, which must pass too. It does not read the archive contents. `doas borg-job-hetzner check --verify-data` does, but it downloads the whole repository.

To inspect the job, run:

```sh
doas systemctl status borgbackup-job-hetzner.timer borgbackup-job-hetzner.service borgbackup-freshness.timer
doas journalctl -u borgbackup-job-hetzner -n 50 --no-pager
```
