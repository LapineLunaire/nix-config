# Automated updates

| UTC | Event |
|---|---|
| 03:00 | Sparkle and Sparxie backups |
| 04:00 | Server upgrades, with up to 15 minutes of jitter |
| 05:00 | Forgejo update and build workflow |
| 12:00 | Borg freshness check; Sparkle and Sparxie email daily while a reboot is pending |

The [update workflow](../.forgejo/workflows/flake-update.yml) and the [validation workflow](../.forgejo/workflows/validate.yml) run their steps from [one script](../.forgejo/ci.sh), which holds the host list, the cache address, and the checks they share. Both first check that the job can read the `lune` cache, because without the [cache credential](secrets.md) `fallback = true` builds from source instead of failing.

The update workflow also supports manual runs. Updates queue per branch, and each run checks out the latest branch to include earlier update commits.

On Mondays and manual runs the job refreshes Home Assistant's container digest; if that fails, the digest stays as it was and the run goes on. Every run sets the CurseForge and Discord Phoenix packages to the versions and hashes in their release lists, and keeps each change only if that package builds. It moves the Caddy DNS plugin to its newest release in the same way, with a hash that matches. It then updates all flake inputs together, since every host shares them, including the coding agents' Superpowers plugin, and refreshes the Caddy plugin hash if the new Caddy needs it. The new inputs must pass the flake check and builds of Sparkle, Camellya, and Kafka.

A failed update restores its files and records a problem; the other updates still go ahead. Pinned values are replaced only where the server's `ciPins` pattern matches exactly once. If anything changed, the job pushes one signed commit with the combined changes: `flake.lock` and the files named in `ciPins`. When the inputs changed and passed, their check and builds already cover the combined changes. Otherwise the job checks all systems again and builds Sparkle, including its guest runners, then Camellya and Kafka. Nothing is pushed if that check or the Sparkle build fails. A desktop that fails this last build does not hold the commit back, because the commit keeps the lock file already on the branch. The job compares the new lock file with the old one using the [check the servers run](../modules/nixos/nix/ci-lock-check.jq). A commit that fails it is still pushed, so that it can be [accepted](#server-upgrades). Sparxie and Silverwolf are evaluated but not built by the x86_64 Linux runner.

The run fails after pushing, and names the cause, when the digest, the CurseForge or Discord Phoenix update, or the input update was rolled back, a desktop was not built, or the servers will refuse the commit. If the branch moved during the run, Git refuses the push and the run fails; run it again.

`CI_SIGNING_KEY` supplies the SSH signing key. The workflow uploads Sparkle and the built desktops to the `lune` cache with `ATTIC_TOKEN` before committing and pushing. A missing token or failed upload blocks the push. The temporary signing key and upload credential are removed when their steps finish. Neither is present while Nix evaluates or builds, and before building, the job makes the runner's step command files root-only, so build users cannot change the environment of the later steps.

The validation workflow checks pushes to `main` and manual runs. It also checks that each `host.autoUpdate.ciPins` pattern matches exactly once in its file. It reports problems after the push and does not hold back upgrades; a server that cannot build a commit keeps its current system and mails the failure. A host that pulls a commit the cache lacks builds the missing parts itself; the next update run that changes something caches the systems again. Validation builds only uncached systems and uploads nothing. Runs queue, oldest first, so every push gets a result; Forgejo does not skip a waiting run when a newer push arrives. The update workflow pushes with the workflow token, which starts no other workflows, so its commits are checked only by its own run.

The job image is part of Sparkle's build, so a script change that needs a new tool in the [image](../hosts/sparkle/guests/ci-runner/image.nix) works only after Sparkle's next upgrade.

## Server upgrades

Sparkle and Sparxie check `origin/main` as described below, then reset `/persist/nix-config` to it. Root owns the checkout and runs these checks, so edit it with `doas`. Sparkle's `origin` is Forgejo. Sparxie's is the GitHub mirror `https://github.com/LapineLunaire/nix-config`, so it deploys only what the mirror holds at upgrade time; the same signature checks apply. This discards uncommitted tracked changes and unpushed commits on the checked-out branch. Commit and push from Camellya, Kafka, or Silverwolf with its configured signing identity.

- `origin/main` must contain the last deployed commit, stored in `/var/lib/nixos-upgrade/deployed-rev` after each successful rebuild. A force push or rollback is refused. The first upgrade on a new host has no stored commit and skips this check.
- From the tip, commits signed with a `ciSigners` key are walked back to a commit signed with an `allowedSigners` key, both in `modules/nixos/nix/auto-update.nix`, or the deployed commit. A signature from `allowedSigners` covers the commit's whole history.
- A CI commit must have one parent and change only flake input versions or text matching the patterns in `host.autoUpdate.ciPins`. Flake inputs keep their sources and dependency wiring, and their `lastModified` dates cannot go back. The check does not prove that a new revision is on the input's branch, and GitHub serves commits from forks through the parent repository, so `CI_SIGNING_KEY` can point an input at any code whose date is not earlier. Guard it like root access to the servers. File modes cannot change. Add new inputs with their lock entries in a signed commit. When the workflow starts refreshing another pinned value, add its file and pattern to `ciPins`.

After a deliberate force push, run `doas rm /var/lib/nixos-upgrade/deployed-rev` on each affected host to accept the rewritten history. The next upgrade still checks commit signatures and CI changes.

A dependency update that adds, removes, renames, or rewires lock entries makes the next CI commit fail this check, and the update run that pushed it fails with a note. Review that commit and push a signed commit on top, such as `git commit --allow-empty -S -m "Accept the flake update"`.

Sparxie reboots when the kernel, kernel modules, or initrd change. Sparkle restarts changed running guests; boot changes need a manual reboot and the pool passphrase. Failed upgrades mail the last 50 log lines. Upgrades and backups never overlap: an upgrade waits for a running backup, and a backup waits for a running upgrade and the reboot it may schedule. Commits pushed after the upgrade check wait for the next night. Desktop activation remains manual.

The 05:00 workflow prepares updates for the following day's upgrade.

Server upgrades do not wait for running jobs, so long or manual workflows can be interrupted. See [guest operations](guests.md#ci-jobs) for the container image and job storage.
