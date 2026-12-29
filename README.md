# nix-config

This repository holds the NixOS and nix-darwin configuration for Camellya, Kafka, Silverwolf, Sparkle, and Sparxie, and for Sparkle's 15 microVM guests. All hosts and guests run NixOS 26.11 from the same flake inputs.

## Quick start

To apply the configuration, run one of these commands in the host's checkout:

```sh
nh os switch .          # Camellya, Kafka
doas nh os switch -R .  # Sparkle, Sparxie
nh darwin switch .      # Silverwolf
```

- The Linux hosts keep the checkout in `/persist/nix-config`. Silverwolf keeps it in `~/projects/nix-config`.
- On the servers, root owns the checkout, because the upgrade checks run in it, and Nix refuses a checkout that another user owns.
- nh refuses to run as root without `-R`.

## Guides

- [Installation and recovery](docs/install.md)
- [Guest operations and backups](docs/guests.md)
- [Network access](docs/network.md)
- [Automated updates](docs/updates.md)
- [Shared secrets](docs/secrets.md)
- [T3 Code](docs/t3-code.md)

## Where things are

| Path | Contents |
|---|---|
| `flake.nix` | Builds every host from upstream modules, a system profile, the host's directory, and user configuration |
| `profiles/` | The desktop and server profiles, their shared NixOS base `nixos.nix`, and Silverwolf's `darwin.nix` |
| `hosts/` | Hardware, networking, secrets, and per-host user settings for each host, and data that several hosts share |
| `modules/nixos/` | NixOS modules, grouped by purpose: system settings, networking, services, programs, desktop settings, Nix maintenance, and microVMs |
| `modules/shared/` | Settings that NixOS and Darwin share |
| `users/` | Carmilla's configuration, and the `t3` user that runs the coding agents |
| `pkgs/` | Packages from this repository |
| `overlays/` | The overlay that adds these packages and patches a few nixpkgs packages |

Profiles keep simple settings in place, and import modules for larger features.

### Hosts and profiles

- `flake.nix` builds each desktop with `mkDesktop` and each server with `mkServer`. Both use `mkHost`.
- Every NixOS system gets the overlay. Every Linux host keeps its checkout at `/persist/nix-config`.
- The guests use `modules/nixos/microvm/guest.nix`.
- Camellya, Kafka, Sparkle, and ci-runner pull from one Attic cache, `lune`. `modules/nixos/nix/attic-client.nix` sets it, and the shared pull token is next to it.

### Shared data

Some data files in `hosts/` hold values that several hosts use:

- `hosts/trusted-subnets.nix` holds the trusted client subnets.
- `hosts/mail.nix` holds the SMTP settings and the service addresses.

`flake.nix` imports these files once, as `sharedData`, and passes them to every NixOS system as module arguments. Modules take them as arguments, and do not import the files.

### Users

- Carmilla's entries on all hosts share the Home Manager programs.
- Camellya and Kafka share `users/carmilla/desktop.nix`, and set their own packages and wallpapers in `hosts/<host>/default.nix`.
- Silverwolf shares the application settings, and also uses Homebrew for its list of macOS applications.

Camellya and Kafka run the T3 Code server as the separate `t3` user, so coding agents cannot read Carmilla's home, use doas, or reach her YubiKey. Carmilla's desktop app is its client.

Agents commit in `t3`'s own clone. Carmilla pulls and signs each commit with `t3-pull`, onto the default branch or onto a pull request's branch. Then she pushes with Git, after one pull or several. See [T3 Code](docs/t3-code.md).

## Development

```sh
nix develop
alejandra .
```

The development shell provides uutils, Alejandra, nixd, SOPS, and age on `x86_64-linux`, `aarch64-linux`, and `aarch64-darwin`. Direnv can load it through `.envrc`.

Entering the shell turns on a Git hook. Before each commit, the hook checks the staged Nix files with Alejandra.

## Check changes

Stage new files before you check them, because a Git-backed flake leaves out untracked files.

```sh
nix fmt --no-write-lock-file -- --check .
nix flake check --all-systems --no-build --no-write-lock-file --option allow-import-from-derivation false
```

The second command evaluates all five hosts, the 15 guests, the formatter, and the development shells. It does not build or activate the systems.
