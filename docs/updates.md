# Automated updates

This guide explains the nightly schedule, the Forgejo workflows that update and check the flake, and the checks that a server runs before it upgrades.

## Schedule

| UTC | Event |
|---|---|
| 03:00 | Sparkle and Sparxie backups |
| 04:00 | Server upgrades, with up to 15 minutes of random delay |
| 05:00 | Forgejo update and build workflow, which prepares the updates for the next day's upgrade |
| 12:00 | Borg freshness check; Sparkle and Sparxie send mail every day while a reboot is pending |

## Workflows

The [update workflow](../.forgejo/workflows/flake-update.yml) and the [validation workflow](../.forgejo/workflows/validate.yml) run their steps from [one script](../.forgejo/ci.sh). The script holds the host list, the cache address, and the checks that both share.

Both workflows first check that the job can read the `lune` cache. Without the [cache credential](secrets.md#attic-cache-token), `fallback = true` would make Nix build from source instead of failing.

The job image is part of Sparkle's build. A script change that needs a new tool in the [image](../hosts/sparkle/guests/ci-runner/image.nix) works only after Sparkle's next upgrade.

### Update workflow

The update workflow runs at 05:00 UTC, and you can also start it by hand. Runs wait in a queue per branch. Each run checks out the latest state of the branch, so it includes the commits of earlier update runs.

Each run tries these updates:

1. On Mondays and on manual runs, it refreshes Home Assistant's container digest. If that fails, the digest stays as it was and the run goes on.
2. It sets the CurseForge package and the Discord Phoenix override to the versions and hashes in their release lists. It keeps each change only if that package builds.
3. It moves the Caddy DNS plugin to its newest release in the same way, with a matching hash.
4. It updates all flake inputs together, because every host shares them. This includes the coding agents' Superpowers plugin. If the new Caddy needs it, the run also refreshes the Caddy plugin hash. The new inputs must pass the flake check and the builds of Sparkle, Camellya, and Kafka.

A failed update restores its files and records a problem. The other updates still go ahead. The run replaces a pinned value only where the server's `ciPins` pattern matches exactly once.

If anything changed, the run pushes one signed commit with all the changes: `flake.lock` and the files named in `ciPins`. Before it pushes:

- If the inputs changed and passed, their check and builds already cover all the changes.
- Otherwise, the run checks all systems again, and builds Sparkle with its guest runners, then Camellya and Kafka.
  - If that check or the Sparkle build fails, the run pushes nothing.
  - If a desktop fails to build, the run still pushes, because the commit keeps the lock file that is already on the branch.
- The run compares the new lock file with the old one, using the [check that the servers run](../modules/nixos/nix/ci-lock-check.jq). It pushes a commit that fails this check anyway, so that you can [accept it](#accept-rewired-flake-inputs).
- The runner is x86_64 Linux, so it evaluates Sparxie and Silverwolf but does not build them.

The run fails at the end, naming each cause, in these cases:

- The container digest, the CurseForge, Discord Phoenix, or Caddy DNS plugin update, or the input update was rolled back. The run still pushes the other changes.
- A desktop was not built. The run still pushes.
- The servers will refuse the commit. The run still pushes.
- The combined changes failed the flake check, or Sparkle was not built. The run pushes nothing.

If the branch moved during the run, Git refuses the push and the run fails. Start it again.

#### Credentials

- `CI_SIGNING_KEY` holds the SSH key that signs the commit. It is a hybrid post-quantum key (ML-DSA-44 with Ed25519). To replace it, run `ssh-keygen -t mldsa44-ed25519 -N '' -C 'CI signing key' -f ci-signing-key`. Put the private key in the secret, put the public key in `ciSigners` in `modules/nixos/nix/auto-update.nix`, and delete both files.
- Before it commits and pushes, the workflow uploads Sparkle and the desktops it built to the `lune` cache, with `ATTIC_TOKEN`. If the token is missing or the upload fails, the run does not push.
- The run removes the signing key and the upload credential when their steps end. Neither is present while Nix evaluates or builds.
- The runner makes its step command files writable by anyone. Before it builds, the job makes their directory accessible only to root, which runs the steps. So build users cannot change the environment of later steps.

### Validation workflow

The validation workflow checks pushes to `main`, and manual runs. It also checks that each `host.autoUpdate.ciPins` pattern matches exactly once in its file.

- It reports problems after the push, and does not hold back upgrades. A server that cannot build a commit keeps its current system and mails the failure.
- A host that pulls a commit that the cache does not have builds the missing parts itself. The next update run that changes something fills the cache again.
- It builds only the systems that are not in the cache, and uploads nothing.
- Runs wait in a queue, oldest first, so every push gets a result. Forgejo does not skip a waiting run when a newer push arrives.
- The update workflow pushes with the workflow token, which starts no other workflows. So only the update run itself checks its commits.

## Server upgrades

Each night, Sparkle and Sparxie check `origin/main` as described below, then reset `/persist/nix-config` to it.

- Root owns the checkout and runs the checks, so edit the checkout with `doas`.
- Sparkle's `origin` is Forgejo.
- Sparxie's `origin` is the GitHub mirror `https://github.com/LapineLunaire/nix-config`. So Sparxie deploys only what the mirror holds at upgrade time. The same signature checks apply.
- **The reset discards uncommitted changes to tracked files, and unpushed commits on the checked-out branch.** Commit and push from Camellya, Kafka, or Silverwolf, with their signing identity.

### Checks before an upgrade

1. `origin/main` must contain the last deployed commit. The host stores that commit in `/var/lib/nixos-upgrade/deployed-rev` after each successful rebuild. So the host refuses a force push or a rollback. On a new host, the first upgrade has no stored commit and skips this check.
2. Starting at the newest commit, the host walks back through commits signed with a `ciSigners` key. It must reach a commit signed with an `allowedSigners` key, or the deployed commit. Both key lists are in `modules/nixos/nix/auto-update.nix`. A signature from an `allowedSigners` key covers the commit's whole history.
3. A CI commit must have one parent. It may only change flake input versions, or text that matches the patterns in `host.autoUpdate.ciPins`.
   - Flake inputs must keep their sources and how they depend on each other.
   - Their `lastModified` dates cannot go back.
   - File modes cannot change.

**Guard `CI_SIGNING_KEY` like root access to the servers.** The check does not prove that a new revision is on the input's branch. GitHub also serves commits from forks through the parent repository. So the key can point an input at any code whose date is not earlier.

Add new inputs, with their lock entries, in a commit that you sign. When the workflow starts to refresh another pinned value, add its file and pattern to `ciPins`.

### Accept a force push

After a deliberate force push, run `doas rm /var/lib/nixos-upgrade/deployed-rev` on each affected host. This accepts the rewritten history. The next upgrade still checks the commit signatures and the CI changes.

### Accept rewired flake inputs

A dependency update can add, remove, rename, or rewire lock entries. Then the next CI commit fails check 3, and the update run that pushed it fails with a note. Review that commit, and push a signed commit on top of it, such as `git commit --allow-empty -S -m "Accept the flake update"`.

### After an upgrade

- Sparxie reboots when the kernel, the kernel modules, or the initrd change.
- Sparkle restarts the running guests that changed. Boot changes need a manual reboot and the pool passphrase.
- A failed upgrade mails the last 50 lines of its log.
- Upgrades and backups never run at the same time. An upgrade waits for a running backup. A backup waits for a running upgrade, and for the reboot that the upgrade may schedule.
- Commits pushed after the upgrade check wait for the next night.
- You activate the desktops yourself.

Server upgrades do not wait for running CI jobs, so they can interrupt long or manual workflows. For the job image and job storage, see [CI jobs](guests.md#ci-jobs).
