# SSH identity and secrets

This guide restores or replaces the keys that hosts and guests use to decrypt their secrets, and Carmilla's YubiKey identity. The install and recovery guides link to it.

## How hosts decrypt secrets

Each NixOS host and guest decrypts its SOPS secrets with its own age key. The key is a hybrid post-quantum key: ML-KEM-768 with X25519.

- A host's key is at `/persist/var/lib/sops-nix/key.txt`. On Sparkle, a guest's key is at `/persist/vms/<name>/var/lib/sops-nix/key.txt`.
- A recipient is the public part of an age key. SOPS encrypts each file for a list of recipients, and `.sops.yaml` lists each key's recipient.
- To print a host's recipient, run `doas sed -n 's/^# public key: //p' /persist/var/lib/sops-nix/key.txt`.
- Activation creates a key only if none exists. A new key cannot decrypt the secrets encrypted for the old one, so restore or create the key before you install.
- Keep the key out of Git, and keep a secure backup of it.

On an installed host, the `sops` shell alias loads the host's age key through doas. The alias is not available in the installer.

Carmilla's Linux login password hash is `carmilla-password-hash` in `users/carmilla/secrets.yaml`. It is encrypted for Camellya, Kafka, Sparkle, and Sparxie. To create or edit it, run `sops users/carmilla/secrets.yaml`. Stage the encrypted file before you evaluate the flake.

When you replace a host or guest age key:

- Update the recipients of every file that lists the key, with `sops updatekeys -y <file>`. Use any key that can still decrypt the file.
- If no such key remains, create the file again from the password manager.
- You cannot copy encrypted values between SOPS files. Decrypt them and encrypt them again.

For the files that several hosts share, see [Shared secrets](secrets.md).

## Desktop identity and secrets

Use these steps on Camellya and Kafka. Run them as root in Bash, in the installer's checkout at `/mnt/persist/nix-config`. `<host>` is `camellya` or `kafka`.

Each desktop's age key must decrypt these files, so each file must list the host's key as a recipient:

- `modules/nixos/nix/attic-client.yaml`, which must contain `attic-pull-token`
- `users/carmilla/secrets.yaml`, which must contain `carmilla-password-hash`
- On Camellya only: `hosts/camellya/secrets.yaml`. Kafka has no host secrets file.

To restore the SSH host key pair and the age key, replace `<identity-directory>` with their backup location, and run the commands below. Root must own the private keys, with mode `0600`. With the original age key, the existing secrets need no new encryption.

```sh
install -d -m 0755 /mnt/persist/etc/ssh
install -m 0600 <identity-directory>/ssh_host_mldsa44_ed25519_key /mnt/persist/etc/ssh/
install -m 0644 <identity-directory>/ssh_host_mldsa44_ed25519_key.pub /mnt/persist/etc/ssh/
install -d -m 0700 /mnt/persist/var/lib/sops-nix
install -m 0600 <identity-directory>/key.txt /mnt/persist/var/lib/sops-nix/
```

If the SSH host key is lost, create a new one. The installer's own `ssh-keygen` may be too old for this key type, so take it from the flake:

```sh
nix --extra-experimental-features 'nix-command flakes' shell --inputs-from . nixpkgs#openssh \
  -c ssh-keygen -t mldsa44-ed25519 -N '' -f /mnt/persist/etc/ssh/ssh_host_mldsa44_ed25519_key
```

Then go back to [installation](install-desktop-profile.md#4-prepare-identity-and-signing-keys) or [recovery](recover-desktop-profile.md#reinstall-from-the-installer).

### Lost desktop age key

If no backup of the age key exists:

1. Create a new key in the installer. `age-keygen` prints its recipient:

   ```sh
   install -d -m 0700 /mnt/persist/var/lib/sops-nix
   nix --extra-experimental-features 'nix-command flakes' shell --inputs-from . nixpkgs#age \
     -c age-keygen -pq -o /mnt/persist/var/lib/sops-nix/key.txt
   ```

2. On the other desktop, which is a recipient of both shared files, set `<host>_host` in `.sops.yaml` to the printed recipient. Then encrypt both files again with the `sops` alias:

   ```sh
   sops updatekeys -y users/carmilla/secrets.yaml
   sops updatekeys -y modules/nixos/nix/attic-client.yaml
   ```

   If the other desktop is not available, do this on Sparkle, which is also a recipient of both files.

3. Commit and push the three changed files.
4. In the installer's checkout, run `git pull` before you install. Creating the user needs the shared password hash.

On Camellya, the age key is the only recipient of the host secrets, so a new key cannot decrypt the existing file. Create the file again with the keys `samba-username` and `samba-password`, and take their values from the password manager:

```sh
rm hosts/camellya/secrets.yaml
nix --extra-experimental-features 'nix-command flakes' shell --inputs-from . nixpkgs#sops \
  -c sops hosts/camellya/secrets.yaml
```

Then go back to [installation](install-desktop-profile.md#4-prepare-identity-and-signing-keys) or [recovery](recover-desktop-profile.md#reinstall-from-the-installer).

## Server identity and state

Use these steps on Sparkle and Sparxie. Run them as root in Bash, in the installer's checkout at `/mnt/persist/nix-config`.

### Restore the host keys

Restore the host's SSH key pair to `/mnt/persist/etc/ssh/` and its age key to `/mnt/persist/var/lib/sops-nix/key.txt`. Root must own the private keys, with mode `0600`. With the original age key, the existing secrets need no changes.

### Create a new host identity

1. Create the keys:

   ```sh
   mkdir -p /mnt/persist/etc/ssh
   nix --extra-experimental-features 'nix-command flakes' shell --inputs-from . nixpkgs#openssh \
     -c ssh-keygen -t mldsa44-ed25519 -N '' -f /mnt/persist/etc/ssh/ssh_host_mldsa44_ed25519_key
   install -d -m 0700 /mnt/persist/var/lib/sops-nix
   nix --extra-experimental-features 'nix-command flakes' shell --inputs-from . nixpkgs#age \
     -c age-keygen -pq -o /mnt/persist/var/lib/sops-nix/key.txt
   ```

2. Set `<host>_host` in `.sops.yaml` to the new age recipient.
3. Encrypt the host secrets again with the old age key. Replace `<old-key-file>` with the path to that key:

   ```sh
   SOPS_AGE_KEY_FILE=<old-key-file> \
     nix --extra-experimental-features 'nix-command flakes' shell --inputs-from . nixpkgs#sops \
     -c sops updatekeys -y hosts/<host>/secrets.yaml
   ```

   If the old age key is lost, create `hosts/<host>/secrets.yaml` again from the password manager, with every secret that the host's configuration declares.

On Sparkle, also do the following:

- For a new SSH host key, set its public key as root's authorized key in `modules/nixos/microvm/guest.nix`.
- For a new age key, repeat step 3 for each guest secrets file whose creation rule includes `sparkle_host`. Use either the old Sparkle age key or that guest's key. If neither key exists, create the guest's file again too.

### Restore the guests

Restore the guest keys and application state under `/mnt/persist/vms/` before the first boot.

For a new Sparkle installation, create each guest's SSH and age keys under `/mnt/persist/vms/<name>/` in the installer, as in [Add a guest](guests.md#add-a-guest). For guests with SOPS files, update their `vm_*` recipients in `.sops.yaml`, and encrypt their secrets files again. Both the guest and Sparkle must stay recipients.

For the format of secret values, see [Secret value formats](secrets.md#secret-value-formats).

Then go back to [installation](install-servers.md#3-prepare-identity-and-signing-keys) or [server recovery](recover-servers.md).

## YubiKey SSH and Git signing

Camellya, Kafka, and Silverwolf use this identity for SSH and for signing Git commits.

The SSH servers on the NixOS hosts and guests accept only hybrid post-quantum key exchange: ML-KEM-768 or NTRU Prime, with X25519. OpenSSH clients offer it by default since version 9.0. Clients without it cannot connect.

To restore the identity:

1. For each YubiKey, run `ssh-keygen -K` in a separate private directory.
2. Compare the downloaded public key with the keys in `users/carmilla/ssh-keys.nix`.
3. Move the matching key pair to:

   ```text
   ~/.ssh/id_ed25519_sk_rk_carmilla
   ~/.ssh/id_ed25519_sk_rk_carmilla.pub
   ```
