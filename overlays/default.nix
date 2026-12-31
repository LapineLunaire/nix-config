final: prev: {
  curseforge = final.callPackage ../pkgs/curseforge {};
  t3-pull = final.callPackage ../pkgs/t3-pull {};

  # SSH askpass helpers must execute; /tmp is mounted with noexec.
  zed-editor =
    if prev.stdenv.hostPlatform.isLinux
    then
      prev.symlinkJoin {
        name = "zed-editor-with-runtime-tmp";
        paths = [prev.zed-editor];
        nativeBuildInputs = [prev.makeWrapper];
        postBuild = ''
          wrapProgram "$out/bin/zeditor" \
            --run 'export TMPDIR="''${XDG_RUNTIME_DIR:?}/zed"' \
            --run '${prev.coreutils}/bin/mkdir -p -m 700 "$TMPDIR"'
        '';
        inherit (prev.zed-editor) version meta passthru;
      }
    else prev.zed-editor;

  # Adds SCRAM-SHA-256, SCRAM-SHA-512 and channel binding to Dino 0.5.1.
  # Backport of commit 86e8645c from https://github.com/dino/dino/pull/1906, without its SASL2 parts: 0.5.1 has no SASL2.
  dino = prev.dino.overrideAttrs (old: {
    patches = (old.patches or []) ++ [./patches/dino-scram.patch];
  });

  # Groups T3 Code's Wayland windows under its launcher instead of the hidden URL handler it writes.
  # The launcher path makes that handler start T3 Code instead of bare Electron.
  t3code = prev.t3code.overrideAttrs (old: {
    buildCommand =
      old.buildCommand
      + ''
        sed -i 's/^StartupWMClass=.*/StartupWMClass=com.t3tools.T3Code/' "$out/share/applications/t3code.desktop"
        wrapProgram "$out/bin/t3code-desktop" --set-default T3CODE_DESKTOP_LAUNCHER_PATH "$out/bin/t3code-desktop"
      '';
  });

  # Discord stops older Phoenix builds from starting while Phoenix is in testing, and nixos-26.11 gets new versions too late.
  # The update workflow sets the version and hash in discord-phoenix.json from Discord's stable release list.
  # Remove this, its workflow step and its ciPins entry once Phoenix stops forcing updates.
  discord-phoenix = let
    pin = final.lib.importJSON ./discord-phoenix.json;
  in
    if prev.stdenv.hostPlatform.system == "x86_64-linux" && final.lib.versionOlder prev.discord-phoenix.version pin.version
    then
      prev.discord-phoenix.overrideAttrs {
        inherit (pin) version;
        src = final.fetchurl {
          url = "https://stable.dl2.discordapp.net/distro/phoenix/stable/linux/x64/${pin.version}/full.distro";
          name = "discord-phoenix-stable-${pin.version}-x86_64-linux.distro";
          inherit (pin) hash;
        };
      }
    else prev.discord-phoenix;

  # Wooting removes old AppImages from its CDN when it releases a new one, so 5.4.2 no longer downloads.
  # Remove this once nixos-26.11 has wootility 5.4.3 (nixpkgs PR 593907).
  wootility = prev.wootility.overrideAttrs (finalAttrs: old: {
    version = "5.4.3";
    src = final.fetchurl {
      url = "https://wootility-updates.ams3.cdn.digitaloceanspaces.com/wootility-linux/Wootility-${finalAttrs.version}.AppImage";
      hash = "sha512-lUdZPhAqk8OrwJRvYNoD0hIOuxg9a6hdVYu3CMLqEA0GmlScj6TLwDsIebcJgIQ1Ez42PfD8B9oE+2dCqnRuRg==";
    };
  });
}
