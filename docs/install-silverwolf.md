# Install Silverwolf

This guide sets up nix-darwin on Silverwolf, an Apple Silicon Mac. It uses the existing `carmilla` account at `/Users/carmilla`.

## What the configuration manages

- Nix and Home Manager install the shared desktop programs, IINA, mtr, and UTM.
- Homebrew installs the [other applications](../users/carmilla/darwin.nix), including all three Proton apps and the Mac App Store apps.
- Each activation updates Homebrew, upgrades the installed applications, and removes formulae and casks that are not listed.
- Nix cleanup runs daily with `nh clean all --keep 3`, which keeps at least three generations of each profile.

## Before you start

1. Check that the Mac runs macOS 26 or later. The `container` formula [needs it](https://formulae.brew.sh/formula/container).
2. Install [Homebrew](https://brew.sh/).
3. Sign in to the Mac App Store.
4. Install multi-user Nix. Open a new terminal and check that `nix --version` works.

## Install

Replace `<repo>` with the repository's clone URL, then run:

```sh
mkdir -p ~/projects
git clone <repo> ~/projects/nix-config
cd ~/projects/nix-config
sudo nix --extra-experimental-features 'nix-command flakes' run --inputs-from . nix-darwin#darwin-rebuild \
  -- switch --flake .#silverwolf
```

If macOS asks you to give the terminal App Management permission while it installs applications, allow it.

The first switch uses the nix-darwin version pinned in the checkout. For later switches, run `nh darwin switch .` in the checkout.

Before you use SSH or sign commits, restore the [YubiKey SSH and Git signing identity](keys.md#yubikey-ssh-and-git-signing).

## Recover

To recover Silverwolf, restore the user data and apply the configuration again.
