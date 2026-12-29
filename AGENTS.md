# Configuration guidance

## Writing

Write comments, documentation, and replies in plain language, as ISO 24495-1:2023 defines it. Readers must get what they need, find it easily, understand it, and be able to use it.

- Start each guide with one or two sentences on what it is for. Put the most important information first.
- Use headings that name the section's subject or task. When you change a heading, update the links to its anchor.
- Use numbered steps for procedures and lists for sets of items. Put a warning before the step it applies to.
- Write short sentences with one main idea each. Use the active voice. In instructions, speak to the reader as "you".
- Use plain, familiar words. Explain a technical term the first time you use it, and use the same term for the same thing throughout.
- Keep comments and documentation short and useful. Leave out comments that repeat the code.
- Explain choices and limitations that the code does not make clear.
- Document only what applies now, in this file too. Git keeps the history.
- Delete comments, documentation, and decisions that no longer apply. Do not keep or rewrite them only to explain the past.
- There is no 80-character line limit for code, comments, or documentation. Break lines where it helps readability.
- Keep related settings together.
- Format Nix with Alejandra.

## Checks

- Add new configuration to the flake's import chain, with all the inputs and upstream modules that it needs.
- Evaluate new modules through the flake's real exports and inputs. Check each host configuration through the flake when you add it. A check of a module on its own does not show that the flake works.
- Do not assume that something works because it is already in the configuration.
- Before you rely on a behavior you are unsure about, test it.
- Say what you checked: syntax, Nix evaluation, builds, or running behavior.
- If a check could not run, say so. Do not report it as passed.

## Commits

- Write one subject line in the imperative mood, with no body or trailers, like the existing `git log`.
- Name the change itself, such as "Share Attic client configuration between desktops and servers", not the reason or the steps.
- Commit only when asked. Do not push unless asked.

## Shared values

- Define a value that several hosts use in one place, and have every host read it from there. This covers cache URLs and public keys, addresses, and secrets.
- Keep a secret that several hosts read in one SOPS file, with all of them as recipients. Do not copy it into per-host or per-profile files, where the copies can drift apart.
