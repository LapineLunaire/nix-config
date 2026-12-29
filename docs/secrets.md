# Shared secrets

This guide lists the SOPS files that several systems read, and explains how to edit them.

## Files and recipients

SOPS files group credentials by the systems that read them. Every recipient of a file can decrypt every secret in it. A secret that several systems read is stored once, in one file with all of them as recipients, so no copies can drift apart.

| File | Keys | Recipients |
|---|---|---|
| `users/carmilla/secrets.yaml` | `carmilla-password-hash` | Camellya, Kafka, Sparkle, Sparxie |
| `modules/nixos/nix/attic-client.yaml` | `attic-pull-token` | Camellya, Kafka, Sparkle, ci-runner |
| `hosts/sparkle/tunnel-web.yaml` | `proxy-private-key`, `sparxie-private-key`, `preshared-key` | Sparkle, Sparxie, proxy |
| `hosts/sparkle/smtp.yaml` | `smtp-password` | Sparkle, Vault, Forgejo, Authelia, Vaultwarden |
| `hosts/sparkle/guests/attic/database.yaml` | `attic-db-password` | Sparkle, PostgreSQL, Attic |
| `hosts/sparkle/guests/authelia/database.yaml` | `authelia-db-password` | Sparkle, PostgreSQL, Authelia |
| `hosts/sparkle/guests/forgejo/database.yaml` | `forgejo-db-password` | Sparkle, PostgreSQL, Forgejo |
| `hosts/sparkle/guests/vaultwarden/database.yaml` | `vaultwarden-db-password` | Sparkle, PostgreSQL, Vaultwarden |

Secrets for one system live in other files:

- A host's own credentials are in `hosts/<host>/secrets.yaml`.
- A guest application's keys are in `hosts/sparkle/guests/<guest>/secrets.yaml`.

To restore or replace the keys that decrypt these files, see [SSH identity and secrets](keys.md).

## Edit a file

- To create or edit a file, run `sops <file>`. The editor shows the values as plain text.
- Values such as SMTP passwords, DNS tokens, and Attic tokens are the secrets themselves.
- Keys that end in `-hash` hold hashes: of Carmilla's login password, of the qBittorrent and Caddy basic-auth passwords, and of Authelia's OIDC client secrets.
- `.sops.yaml` sets the recipients of new files. After you change the recipients of an existing file, run `sops updatekeys -y <file>`.
- Stage new encrypted files before you check the flake, because a Git-backed flake leaves out untracked files.

## Secret value formats

- Keep passwords and values that go into configuration templates on one line.
- File secrets, such as SSH private keys and WireGuard configurations, keep the multiline format they need.
- Follow each application's quoting rules, such as Authelia's single-quoted YAML and ejabberd's block scalars.
- The Attic and Vaultwarden database passwords must be safe to use in URLs. For example, make one with `openssl rand -hex 32`.

## Attic cache token

Camellya, Kafka, Sparkle, and ci-runner share one Attic pull token. It needs read access to the `lune` cache, and no write access. The Forgejo `ATTIC_TOKEN` secret is a separate token, with read and push access to the cache.

On ci-runner, the runner mounts the guest's own netrc file at `/etc/nix/netrc`, read-only, in every job:

- Only root can read the file, and build users cannot.
- The runner reads the file for each new job, so a new token reaches the next job without a runner restart.
- The token never enters the job environment.
- The job image holds no credentials.

## SMTP password

Sparkle and its applications read the SMTP credentials from `hosts/sparkle/smtp.yaml`. Keep the credential valid for their SMTP account and sender address.

Sparxie has its own SMTP password for the same account, in `hosts/sparxie/secrets.yaml`. It is not a copy. Keep the two separate, so that a leak from the public VPS does not expose Sparkle's password.

## Database passwords

On Sparkle, the application guest and the PostgreSQL guest read each application's database password from the same file.

- When you update the file, the unit that sets the password restarts on PostgreSQL, and so does the application or its secret template.
- The guest update must reach both systems. While one VM has restarted and the other has not, their credentials can briefly differ.
- Change an application's database password and the matching PostgreSQL role secret together.
