{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (config.host) flakePath;
  # The origin branch verified before each upgrade.
  branch = "main";
  # Trust these keys to sign any upgrade, regardless of the principal Git reports.
  allowedSigners = pkgs.writeText "git-allowed-signers" ''
    # YubiKey resident keys
    ${lib.concatMapStringsSep "\n" (key: "* ${key}") (import ../../../users/carmilla/ssh-keys.nix)}
  '';
  # Trust this key only for flake input updates and the values in host.autoUpdate.ciPins.
  ciSigners = pkgs.writeText "git-ci-signers" ''
    # CI signing key (Forgejo Actions), a hybrid post-quantum key (ML-DSA-44 with Ed25519)
    * ssh-mldsa44-ed25519 AAAAE3NzaC1tbGRzYTQ0LWVkMjU1MTkAAAVA1hvs9u4cywDbFvd8drTV7DFQR0QNW9A5n6xIRR3g50QqQpWcx+huYzv54HF3eMpqiU6e+0m8gXqL0/r9eK7pjI3rQp3kzC1gGppMPCo9qqIAARx4y/9mnzNoANXuuN+w34p+XP67ckhJMbna573xd3paQXh+ffRUaXbznocgY4iVFb4pYke/+QlV4Vg3SC3mW0peI7sw6O4ttNMf2UwKASac/LmXWDae479Oyg7KpscJ5UlqNxSsUdspHd/fZTK4h2dgb2A09RZDCr/cu/bcRcYSQQglWPkhosuvX/BAqR2XH0hmaCk0rlzD/8Nr3daodfcEXWynMS2FomuM6IFVEmFTOUJvuLZgp6NDtI5v5d3BqaKefMiexTCoNNFrlFNKMZPgSI9bn1Y5U6pfOeUcB2YfGJJ/4rCKwuWsiQ0XoQpwrlxPFZGtIl5jyKs1PNwSsmvt7B4YpaIx00f+pB5gp5liEvzB8k3tKpdsMW33OjgP5vNdRpg0QEWK+MSAbjOqdre8A0W3aHkAn7QhPhb3FYQLYYIaMUOPKxjbnxk+PzRGB2WstC0+DnyT2NAHVOPEbqyl2OT02ZN90DUqG4hhDdhNMexafJx6AsCo1g8nwaJa2trcE5dUzRd3ABFMHwKtvl/1vFhTBlcb/o/kmzlX0Z3TMcU4MXZKL4vF+1R5n3P/nWwfGUeUK9ukboHnkGo7yFzULjPiKk9hOs/BTVjIn15jMGneaInEaNC79AdiHFrR25TOAqzQEC9E9kHi75tCMjF7Qd/kjzt5OcXj0aWGBzpEogASs5R1vtr014Rai2ZFwzN2CbS6SowPzbQnjHVAmcjuxObmsTBzrVu/FhL7zSuULwzE5wx3JYRW0tNMTUvdRdClIieZCZ+7DZEh07anO0WkdXaD58NpokvIiI7T56ZBP5QlY2iOch+cryHKSW6o04QH861oOqSTSdh6Tt0qtWdaAvzEmHouy4Cn3lg/JsthzZ9pSeT4n6fdlNb3hTv1n31ekAWHzmKIVOXS9DWCCrvq/cFz9WWGQMVeCltI6tF4oiXv4QfAC+9m+6kYVsdBocH6F7aqWngfcqs2bhyiVnvoGb+y8Ry9Plaw2eEyE5Jmoe95J5MdH4zb8D80CDAzCbWhHpGvoYiBOYBVnfM0e+WIvfXzQ7y7o2/fcTOeMaGCMFqioPugiKCtehqpMJ4DYYuJ+N9cRbHHzj1d3XkhGMIoUVWJYBsXl3Iv5GIlvoOK3+gtPzA8MqauJ6+M9vCmPasnq+tQbnGjhKCWjadx/XgN0oyVuDkIKUDIaYDQtjdREEbwluzOOJcpGZjaW/IMYlTw5xQn2iyzsRmCk+D/cc5w1ErxjO9zL1n7h27u9R4ezjMpjN/EvfZz8wrhujNrEMUa9ITJdSo4MJ40aI47WgJitF2Lw2L2YUxlU5qKxnnbL/9yW2K7agmzGBP/s7Db09ok2BOPSIq1kKlpopW4MSQcNand9r43l1TnzYDFf6NuzWpzQTW6yvDGKTTT9NF0a6cA2717ojtQUef7WorqMlekY5Q2oIBv2rm0M12SCNsDPeOed974Nc88cLoHPxJl2TYYJfSNbsbzEuhDZPU9spB1OnDbsrGtu2P89NNFvHqUcjDfSXgEjYL+SaE9vZn2LCMJuGVFYy46t7KPKmGapNVEzMi+P/BJ90aKLbyAkj0nwiEqYlLGOLaHyhjGWAWHVJW4DT4Qv3ZYk4+Ry/zPs2mNqULfqZEkia5NAd2JuoCdtSk9u0VM3HHGlB7AIydiNX5XNhT79HJ16OZygydD
  '';
in {
  imports = [../services/mail-relay.nix];

  # .forgejo/ci.sh reads these patterns from Sparkle's configuration.
  options.host.autoUpdate.ciPins = lib.mkOption {
    type = lib.types.attrsOf lib.types.str;
    default = {};
    description = "Files besides flake.lock that CI-signed commits may change, each mapped to an extended regular expression matching the only text that may change on a line.";
  };

  config = {
    host.autoUpdate.ciPins = {
      "modules/nixos/services/caddy-plugin.json" = ''^\{"version": "v[0-9]+\.[0-9]+\.[0-9]+", "hash": "sha256-[A-Za-z0-9+/]{43}="\}$'';
      "hosts/sparkle/guests/homeassistant/pin.json" = ''^\{"digest": "sha256:[a-f0-9]{64}"\}$'';
      "pkgs/curseforge/pin.json" = ''^\{"version": "[0-9]+\.[0-9]+\.[0-9]+-[0-9]+", "hash": "sha512-[A-Za-z0-9+/]{86}=="\}$'';
      "overlays/discord-phoenix.json" = ''^\{"version": "[0-9]+\.[0-9]+\.[0-9]+", "hash": "sha256-[A-Za-z0-9+/]{43}="\}$'';
    };

    system.autoUpgrade = {
      enable = true;
      # The upgrade script expands $rev to the verified commit below.
      flake = "git+file://${flakePath}?rev=$rev";
      allowReboot = lib.mkDefault true;
      upgrade = false;
      dates = "04:00";
      randomizedDelaySec = "15min";
      persistent = true;
    };

    # Keep the deployed commit writable only by root.
    systemd.services.nixos-upgrade.serviceConfig.StateDirectory = "nixos-upgrade";
    systemd.services.nixos-upgrade.script = let
      deployedRev = "/var/lib/nixos-upgrade/deployed-rev";
      jq = "${pkgs.jq}/bin/jq";
      # Join with the indentation of the case arms around them.
      ciPinCases =
        lib.concatStringsSep "\n      " (lib.mapAttrsToList (path: pattern: ''${lib.escapeShellArg path}) same_except "''${parents[1]}" "$1" "$path" ${lib.escapeShellArg pattern} ;;'')
          config.host.autoUpdate.ciPins);
      # Refuse rollbacks: origin/${branch} must contain the deployed commit.
      # Walk back through CI-signed commits to a trusted or deployed commit. A trusted signature covers its whole history.
      # CI may only move locked versions forward on unchanged sources, or change the values in host.autoUpdate.ciPins.
      verifyOriginBranch = pkgs.writeShellScript "verify-origin-${branch}" ''
        set -euo pipefail
        # Root owns the checkout; Git refuses one that another user owns.
        # Nix ignores replace refs and grafts, so Git must check the same commits Nix builds.
        git() { GIT_GRAFT_FILE=/dev/null ${pkgs.gitMinimal}/bin/git --no-replace-objects -C ${flakePath} "$@"; }

        refuse() {
          echo "refusing to upgrade: $*" >&2
          exit 1
        }

        signed_by() {
          git -c gpg.format=ssh -c gpg.ssh.allowedSignersFile="$2" -c gpg.ssh.program=${pkgs.openssh}/bin/ssh-keygen verify-commit "$1" 2> /dev/null
        }

        # Print a digest of the file with each match of the pattern replaced, followed by the number of matches.
        # The count catches a commit that replaces a match with the literal text PINNED. The digest keeps bytes that a
        # shell variable would drop. awk reads the pattern from the environment, so backslashes reach it unchanged.
        pinned_digest() {
          git show "$1:$2" | pattern=$3 ${pkgs.gawk}/bin/awk '{ n += gsub(ENVIRON["pattern"], "PINNED") } 1; END { print n + 0 }' | ${pkgs.coreutils}/bin/sha256sum
        }

        # Allow only changes matching the pattern.
        same_except() {
          local before after
          before=$(pinned_digest "$1" "$3" "$4")
          after=$(pinned_digest "$2" "$3" "$4")
          [ "$before" = "$after" ] || refuse "CI commit $2 changes $3 beyond its pinned value"
        }

        # Keep the dependency graph and sources fixed.
        check_lock() {
          ${jq} -e -n --slurpfile old <(git show "$1:flake.lock") --slurpfile new <(git show "$2:flake.lock") -f ${./ci-lock-check.jq} > /dev/null \
            || refuse "CI commit $2 changes a flake input source or moves an input back"
        }

        check_ci_commit() {
          local parents changes status path
          read -ra parents <<< "$(git rev-list --parents -n 1 "$1")"
          [ "''${#parents[@]}" -eq 2 ] || refuse "CI commit $1 does not have exactly one parent"
          [ -z "$(git diff --no-renames --summary "''${parents[1]}" "$1")" ] || refuse "CI commit $1 changes file modes or types"
          changes=$(git diff --no-renames --name-status "''${parents[1]}" "$1")
          while IFS=$'\t' read -r status path; do
            [ -n "$status" ] || continue
            [ "$status" = M ] || refuse "CI commit $1 adds, deletes, or retypes $path"
            case $path in
              flake.lock) check_lock "''${parents[1]}" "$1" ;;
              ${ciPinCases}
              *) refuse "CI commit $1 changes $path" ;;
            esac
          done <<< "$changes"
        }

        git fetch --prune origin ${branch}
        # Git would prefer a tag named origin/${branch}, such as one a manual pull fetched, over the remote-tracking branch.
        rev=$(git rev-parse --verify "refs/remotes/origin/${branch}^{commit}")

        deployed=
        if [ -e ${deployedRev} ]; then
          deployed=$(${pkgs.coreutils}/bin/cat ${deployedRev})
          [[ $deployed =~ ^[0-9a-f]{40}$ ]] || refuse "invalid deployed commit in ${deployedRev}"
        fi
        if [ -n "$deployed" ] && ! git merge-base --is-ancestor "$deployed" "$rev"; then
          refuse "origin/${branch} $rev does not contain the deployed commit $deployed"
        fi

        commit=$rev
        until [ "$commit" = "$deployed" ] || signed_by "$commit" ${allowedSigners}; do
          signed_by "$commit" ${ciSigners} || refuse "$commit is not signed by a trusted key"
          check_ci_commit "$commit"
          commit=$(git rev-parse "$commit^")
        done

        git reset --hard "$rev" > /dev/null
        printf '%s\n' "$rev"
      '';
    in
      lib.mkMerge [
        (lib.mkBefore ''
          rev=$(${verifyOriginBranch})
        '')
        # Reached only after the rebuild succeeds.
        (lib.mkAfter ''
          printf '%s\n' "$rev" > ${deployedRev}.tmp
          ${pkgs.coreutils}/bin/mv -f ${deployedRev}.tmp ${deployedRev}
        '')
      ];

    host.mailOnFailure.nixos-upgrade = "nixos-upgrade failed";

    systemd.services.reboot-pending = {
      description = "Mail when the running kernel differs from the installed one";
      serviceConfig.Type = "oneshot";
      script = ''
        set -euo pipefail
        booted=$(${pkgs.coreutils}/bin/readlink /run/booted-system/{initrd,kernel,kernel-modules})
        current=$(${pkgs.coreutils}/bin/readlink /run/current-system/{initrd,kernel,kernel-modules})
        if [ "$booted" != "$current" ]; then
          printf 'The installed kernel is not running yet.\n' | ${config.host.sendAlert} 'reboot pending'
        fi
      '';
    };

    systemd.timers.reboot-pending = {
      wantedBy = ["timers.target"];
      timerConfig = {
        OnCalendar = "12:00";
        Persistent = true;
      };
    };
  };
}
