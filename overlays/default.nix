final: prev: {
  curseforge = final.callPackage ../pkgs/curseforge {};
  discord-phoenix = final.callPackage ../pkgs/discord-phoenix {};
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

  # Discord loads its bundled modules only when build_info.json sets these keys. Remove this once nixos-26.11 has nixpkgs PR 596428.
  # Discord also keeps module data, such as crash and voice logs, under localModulesRoot, so it cannot write them in the store.
  discord =
    if prev.stdenv.hostPlatform.isLinux
    then
      prev.discord.override {
        unwrappedDiscord = prev.discord.unwrappedDiscord.overrideAttrs (old: {
          nativeBuildInputs = old.nativeBuildInputs ++ [final.jq];
          postInstall =
            (old.postInstall or "")
            + ''
              buildInfo="$out/opt/Discord/resources/build_info.json"
              jq --arg modules "$out/opt/Discord/modules" '.disableUpdater = true | .localModulesRoot = $modules' "$buildInfo" > build_info.json
              mv build_info.json "$buildInfo"
            '';
        });
      }
    else prev.discord;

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
