# T3 Code

This guide sets up the T3 Code server on Camellya and Kafka, and explains how to review and land the commits that its coding agents make.

## How it works

Camellya and Kafka run the T3 Code server as the `t3` user, on port 3773. Its home is `/var/lib/t3`.

- Lingering starts the server at boot.
- The firewall lets only the trusted subnets reach it, as for SSH. Kafka also needs a trusted NetworkManager connection.
- `t3` is a system account, so the login screen does not list it.

Carmilla's desktop app is a client of the server. A rebuild keeps the app's local environment turned off, because that would run agents as Carmilla. In this mode, the app's native folder picker is also off.

### What agents can and cannot do

The `t3` user has its own Claude Code, Codex, Git, and Forgejo logins.

- It is not in `wheel`.
- It cannot read Carmilla's home or `/persist/nix-config`.
- It cannot sign commits.
- Agents can still read files that everyone can read, use the network, and build with Nix.

The `t3` Forgejo account is restricted, so it sees only what it is given. It belongs to the `ReadOnly` team of the `lune` organization, which can read all of the organization's repositories and write to none. Agents only fetch from Forgejo. Carmilla pulls their work [on the host](#pulling-agent-work).

## Setup

Quit the app, and switch from a normal terminal. Package updates restart the service and interrupt its agents. An open app can undo its settings when it closes.

1. Open a shell as `t3`:

   ```sh
   doas machinectl shell t3@
   ```

2. In that shell, log in with `claude` and with `codex login`.
3. Create an SSH key with `ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519`. Add `~/.ssh/id_ed25519.pub` to the `t3` Forgejo account.
4. Clone the repositories that agents work on over SSH into the home directory, for example `git clone forgejo@git-ssh.lunaire.moe:lune/nix-config.git`. By default, `t3-pull` looks for `/var/lib/t3/<name of your checkout>`.
5. Run `t3 pair`, and note the token.
6. As Carmilla, pair the app once on each host. Use the loopback address, because the LAN address in the printed link changes between networks:

   ```sh
   t3code-desktop "t3code://pair?pairingUrl=http%3A%2F%2F127.0.0.1%3A3773%2Fpair%23token%3D<token>"
   ```

7. Add the cloned repositories as projects in the app.

To check the service, run `doas systemctl --user -M t3@ status t3code`. To read its logs, run `doas journalctl _SYSTEMD_USER_UNIT=t3code.service`.

## Pulling agent work

Agents follow [their instructions](../users/t3/agents.md):

- Each change is one commit, on a local branch in `t3`'s clone, started from the default branch.
- The agent runs the checks that cover the change.
- The agent reports the host, the clone's path, the branch, the commit SHA, and the check results.

Follow-up work on a pull request starts from that pull request's branch instead. See [Pull request branches](#pull-request-branches).

### Pull a commit

`t3-pull` is installed on Camellya and Kafka. Run it in a clean checkout of the default branch. The YubiKey signs and pushes, so work on the host that it is plugged into.

```sh
t3-pull [--check] [--host <host>] [--onto <your branch>] <branch> [t3 repository path]
```

- `--host` pulls from the other desktop, for example `--host camellya` on Kafka.
- The repository path is `/var/lib/t3/<name of your checkout>` by default. If the agent reported another path, pass it, with or without its `/.git`.
- `--check` runs the formatting check and the flake check of all systems after the commit lands.
- `--onto` lands the commit on a pull request's branch. See [Pull request branches](#pull-request-branches).

When `t3-pull` refuses, its message says what to do next.

### Your branch

First, `t3-pull` fetches your branch's remote. This also updates which branch it records as the remote's default branch. Your branch must track the remote's default branch.

- If your branch is behind the remote's branch, `t3-pull` fast-forwards it.
- If your branch is ahead, for example with commits you pulled before and have not pushed, the commit lands on top of them. So you can pull several branches and push once.
- If your branch has diverged from the remote's branch, `t3-pull` refuses it.

### The fetch from `t3`

Then `t3-pull` fetches the agent's branch over SSH, as `t3`. Everything on the `t3` side runs as `t3` and is under the agent's control. So `t3-pull` treats everything it receives as hostile.

- The SSH connection forwards nothing, and does not reuse a shared SSH connection.
- On this host, it connects to `127.0.0.1` and trusts only the host key in `/etc/ssh`.
- Another host must already be in your known hosts, because `t3-pull` does not ask about new host keys. Run `ssh t3@<host> true` once, and check the key.
- Each fetch can ask you to touch the YubiKey.
- The fetch refuses malformed Git objects, such as trees that hold a path twice. It does not fetch submodules.
- The fetch stops after 10 minutes or 1 MiB of messages. It keeps what it receives as one pack.
- Every Git command that reads what came from `t3`, up to the signing, runs with memory, CPU-time, and file-size limits.

### What it accepts

`t3-pull` takes one commit with one parent. The parent must be on the remote's default branch, not on a commit that you have not pushed. Git's fetch tells the `t3` side the IDs of the commits your checkout has, pushed or not, but not their contents.

Before it asks you anything, `t3-pull` uses `git merge-tree` to work out what applying the commit to your branch gives. This does not touch the work tree. It refuses the commit if any of these is true:

- The commit conflicts with your branch, or changes nothing there.
- It would overwrite or delete files that Git does not track, including ignored files such as a local `.env`.
- The message or the headers contain any of the characters that the review shows as escapes. See [The review](#the-review).
- The commit has an encoding header.
- The message is empty, or starts with a blank line.
- The commit is over 64 KiB.
- The diff is over 16 MiB, which is too much to review.

The message lands on the default branch exactly as it is, so `t3-pull` refuses any message it cannot show you faithfully.

Everything that `t3-pull` shows compares your branch with the result of the merge. So what you review is the tree that lands. If the default branch moved past the agent's commit, or your branch has commits that the default branch does not have, `t3-pull` says by how many commits.

### Git settings that stop it

`t3-pull` does not run while your Git config sets any of these:

- a merge driver, which would run on the agent's files while merging
- a hook (`hook.<name>.command`), which ignores `core.hooksPath` and would run while fetching and landing the commit
- `fetch.fsck`, which would let malformed objects through
- `fetch.uriProtocols`, which would let the `t3` side send Git to download from other URLs
- `promisor.acceptFromServer` or `promisor.acceptFromServerUrl`, which would let the `t3` side send Git to other URLs and add remotes to your config

### The review

`t3-pull` shows the diff in `less`, not in your pager, because a pager can act on the text. For example, nvimpager follows Vim modelines unless Git started it. `less` runs with `LESSSECURE`, and without any of your `LESS` variables.

The diff is shown as text:

- It includes every submodule.
- It uses no external diff or textconv programs.
- Neither `.gitattributes` marking files as binary nor your diff settings can hide anything.
- A renamed or copied file shows in full, as a new file.

After the diff, `t3-pull` shows the commit's SHA, its message, and the diff stat.

Everything it shows, including the output of Git and of the fetch, shows these characters as `\x{..}` escapes, so they cannot send commands to your terminal or hide in the text:

- control characters
- invalid UTF-8
- invisible characters, such as bidi controls and zero-width characters
- spaces other than the plain space

SSH ends its messages with a carriage return before the newline. `t3-pull` drops a carriage return right before a newline from the output of Git and of the fetch. The diff keeps it.

An escape looks the same as its characters typed out. So if the diff contains any escapes, `t3-pull` says so after the diff.

### Files that act later

`t3-pull` also lists changed files that take effect later. The list is a reminder, not a complete check. Read the whole diff, and check that the SHA is the one that the agent reported.

- Git hooks in `.githooks` or wherever `core.hooksPath` points, and the hooks and settings of husky, pre-commit, and lefthook
- files that your Git config includes
- workflows in `.forgejo`, `.gitea`, and `.github`
- `flake.nix` and `flake.lock`
- project settings in `.codex`, `.mcp.json`, `.vscode`, and `.zed`
- `.lfsconfig` and `.gitmodules`
- every file in a directory that Git could take for a bare repository: one that holds `HEAD`, or `objects` and `refs`. Git reads the `config` in such a directory. Your Git config sets `safe.bareRepository` to `explicit`, so Git uses such a directory only when `--git-dir` or `GIT_DIR` names it.
- in any directory: `.envrc` and the `.direnv` profiles that nix-direnv sources, `.sops.yaml`, `.gitattributes`, project settings in `.claude`, skills and plugins in `.agents`, and agent instructions in `AGENTS.md`, `AGENTS.override.md`, `CLAUDE.md`, and `CLAUDE.local.md`
- any symlink and any submodule

**A change under `.forgejo` runs on the runner as soon as you push.** It runs with the repository's secrets, including `CI_SIGNING_KEY`, which the servers trust.

### Encrypted files

`t3-pull` lists changed files that look encrypted with SOPS separately. Anyone can encrypt values to the public keys in `.sops.yaml`, and the diff shows only ciphertext. So the agent could replace a secret with one that it chose.

After the commit lands, check the values with `sops decrypt <file>` before you push. `t3-pull` looks for the `sops` metadata key and for SOPS ciphertext. Escapes in YAML or JSON can hide both, so treat any ciphertext in the diff the same way.

### Landing the commit

1. Before it asks you to confirm, `t3-pull` discards any pending terminal input, so keys that you typed during the fetch or the review cannot confirm. It leaves piped input alone.
2. After you confirm, it checks that your branch has not changed, and that no untracked files are in the way.
3. It makes a signed commit of the tree and message that you reviewed, on top of your branch. If signing fails, nothing has changed.
4. It checks both conditions again, and fast-forwards your branch to the new commit, with Git hooks turned off.

Your Git identity is the commit's author and committer, so platforms that credit code count it as yours. The agent's name and dates do not land.

Push the commit yourself with `git push`. The servers deploy it only because you signed it. See [Server upgrades](updates.md#server-upgrades).

### After the commit lands

From the fast-forward on, the work tree holds the agent's files, and they run as you:

- The agent's `.gitattributes` chooses which files the fast-forward runs your Git filters on, such as Git LFS.
- It can also make Git rewrite the files that it checks out, for example with `working-tree-encoding`, so that they differ from the diff you reviewed.
- direnv loads the development shell at your next prompt.
- `--check` runs the flake's formatter.
- Your next `git commit` or `git push` runs the hooks in `.githooks`.
- Files that your Git config includes take effect, with any hooks they set.

So review the commit before you confirm. Do not open the `t3` user's directories, or enter a development shell from them.

### If the commit conflicts

- If the commit conflicts with the default branch, ask the agent to rebase.
- If it conflicts only with commits that you have not pushed, push those first. The agent can only rebase onto what it can fetch.

Once you have pushed, the agent deletes its branch.

### Pull request branches

For a follow-up commit on a pull request, such as a fix after a review, the agent starts from the pull request's branch and reports the command to run. Check that branch out, and name it with `--onto`:

```sh
git switch <your branch>
t3-pull --onto <your branch> <branch> [t3 repository path]
```

The branch needs an upstream branch. The upstream branch can be in a fork, and can have another name. Everything above then applies, with that upstream branch in place of the default branch:

- `t3-pull` fetches the upstream branch's remote.
- If your branch is behind, it fast-forwards it. If your branch is ahead, the commit lands on top of the commits that you have not pushed.
- The commit's parent must be in the upstream branch's history.
- It shows, signs, and lands what the commit gives on your branch.

The fetch from `t3`, the checks on the message, and the signing are the same.

`t3-pull` never guesses the target from the branch you are on:

- Without `--onto`, it lands only on a branch that tracks the default branch.
- With `--onto`, it lands only on the named branch, and only while that branch is checked out.

So a commit cannot land on a pull request's branch just because you happened to be on it, or on another branch than the one you named.

Only `t3` can read the agent's clone, so `git fetch <host>:/var/lib/t3/<name>` fails under your own login. `t3-pull` logs in as `t3`.
