# Discord's native client, from the stable channel. Remove this once nixos-26.11 has discord-phoenix, which this follows:
# nixpkgs PR 600743, backported to release-26.11 in PR 608193.
{
  brotli,
  buildFHSEnv,
  discord,
  fetchurl,
  lib,
  makeDesktopItem,
  runCommand,
}: let
  pname = "discord-phoenix";
  # The update workflow sets the version and hash in pin.json from https://updates.discord.com/distributions/phoenix/manifests/latest?channel=stable&platform=linux&arch=x64.
  inherit (lib.importJSON ./pin.json) version hash;
  src = fetchurl {
    url = "https://stable.dl2.discordapp.net/distro/phoenix/stable/linux/x64/${version}/full.distro";
    inherit hash;
  };

  # The distro is a Brotli-compressed tar with the app under files/.
  payload = runCommand "${pname}-payload-${version}" {nativeBuildInputs = [brotli];} ''
    mkdir -p $out
    brotli -dc ${src} | tar -xf - --strip-components=1 -C $out files
    test -x $out/bin/discord-phoenix
  '';

  # The window's app ID is com.discord.libdiscord, so Plasma takes its icon from this entry.
  desktopItem = makeDesktopItem {
    name = "com.discord.libdiscord";
    desktopName = "Discord Phoenix";
    genericName = "Instant Messenger";
    exec = "${pname} %u";
    icon = "com.discord.libdiscord";
    mimeTypes = ["x-scheme-handler/discord"];
    startupWMClass = "com.discord.libdiscord";
    categories = ["Network" "InstantMessaging"];
  };
in
  buildFHSEnv {
    inherit pname version;

    runScript = "${payload}/bin/discord-phoenix";

    profile = ''
      export GIO_EXTRA_MODULES=/usr/lib/gio/modules''${GIO_EXTRA_MODULES:+:$GIO_EXTRA_MODULES}
    '';

    targetPkgs = pkgs:
      with pkgs; [
        # Linked
        alsa-lib
        at-spi2-core
        cairo
        cups.lib
        dbus.lib
        expat
        glib
        libgbm
        libx11
        libxcb
        libxcomposite
        libxdamage
        libxext
        libxfixes
        libxkbcommon
        libxrandr
        nspr
        nss
        pango
        systemdLibs

        # Opened by name at run time
        curl.out
        fontconfig
        gdk-pixbuf
        gst_all_1.gst-plugins-base
        gst_all_1.gstreamer
        gtk3
        krb5.lib
        libglvnd
        libpulseaudio
        libva
        libxcursor
        pciutils
        pipewire
        speechd-minimal
        vulkan-loader
        wayland

        glib-networking
        gst_all_1.gst-libav
        gst_all_1.gst-plugins-bad
        gst_all_1.gst-plugins-good
        mesa

        # Run as commands
        xdg-utils
        zenity
      ];

    extraInstallCommands = ''
      mkdir -p $out/share
      ln -s ${desktopItem}/share/applications $out/share/applications
      # x86_64 builds ship no icon, so copy the one from the Electron client.
      install -Dm444 ${discord.unwrappedDiscord}/opt/Discord/discord.png $out/share/icons/hicolor/256x256/apps/com.discord.libdiscord.png
    '';

    meta = {
      description = "Discord's native desktop client";
      homepage = "https://discord.com/";
      license = lib.licenses.unfree;
      platforms = ["x86_64-linux"];
      sourceProvenance = [lib.sourceTypes.binaryNativeCode];
      mainProgram = pname;
    };
  }
