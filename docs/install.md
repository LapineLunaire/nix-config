# Installation and recovery

Use this page to find the guide for installing or recovering a host.

| Host | Install | Recover |
|---|---|---|
| Camellya and Kafka | [NixOS on LUKS and btrfs](install-desktop-profile.md) | [Existing volumes](recover-desktop-profile.md) |
| Silverwolf | [nix-darwin on macOS](install-silverwolf.md) | [Restore user data and apply the configuration again](install-silverwolf.md#recover) |
| Sparkle and Sparxie | [NixOS on ZFS](install-servers.md) | [Existing pools or Borg archives](recover-servers.md) |

These guides link to the following guides for keys and storage:

- [SSH identity and secrets](keys.md): host keys, age keys, and the YubiKey identity
- [Secure Boot and TPM2](secure-boot.md): boot signing keys and disk unlock
- [Vault pool setup and recovery](vault.md): the storage pool of Sparkle's vault guest
