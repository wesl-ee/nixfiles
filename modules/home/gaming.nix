# Emulation tier - divinity only.
# Game images and emulator profiles (saves, memcards, BIOS) live on /mnt/steam
# so a rebuild never touches them; $HOME just holds symlinks into that disc.
{ config, lib, pkgs, ... }:
let
  steam = "/mnt/steam";
  link = config.lib.file.mkOutOfStoreSymlink;

  # nixpkgs dropped duckstation at upstream's request; the AppImage is the
  # sanctioned distribution now. Pinned to a tagged release, not the rolling
  # "latest" tag, so the hash stays meaningful.
  duckstation = pkgs.appimageTools.wrapType2 rec {
    pname = "duckstation";
    version = "0.1-11609";
    src = pkgs.fetchurl {
      url = "https://github.com/stenzek/duckstation/releases/download/v${version}/DuckStation-x64.AppImage";
      hash = "sha256-CaA+tOWx0DCYw2FtqGzqcpu2C1MykbINhjt1j9vXVr0=";
    };
  };

  # nixpkgs pins rpcs3 to an April 2026 source, which speaks RPCN protocol 30;
  # the server moved to 31 in cb175278 (Aug 2026) and rejects anything older, so
  # this tracks upstream's per-commit AppImage instead. That image is uruntime
  # with a dwarfs payload rather than squashfs, so appimageTools cannot unpack it
  # on its own - the runtime extracts itself and wrapAppImage takes the tree.
  rpcs3 = let
    version = "0.0.42-19873";
    commit = "98906eb0357823aa84997a1ce06406a66fde3722";
    image = pkgs.fetchurl {
      url = "https://github.com/RPCS3/rpcs3-binaries-linux/releases/download/build-${commit}/rpcs3-v${version}-${builtins.substring 0 8 commit}_linux64.AppImage";
      hash = "sha256-0QIgkL13wlhx9sMDcp90YGJnxvVh25X7R7zc00OKBMg=";
    };
  in pkgs.appimageTools.wrapAppImage {
    pname = "rpcs3";
    inherit version;
    contents = pkgs.runCommand "rpcs3-${version}-extracted" { } ''
      install -m755 ${image} ./rpcs3.AppImage
      ./rpcs3.AppImage --appimage-extract > /dev/null
      mv AppDir $out
    '';
  };

  # MAME keeps roms and its writable state (nvram is where DDR cabinet
  # settings live) on /mnt/steam rather than in $HOME.
  mame = pkgs.writeShellScriptBin "mame" ''
    exec ${pkgs.mame}/bin/mame \
      -rompath ${steam}/games/mame \
      -cfg_directory ${steam}/emu/mame/cfg \
      -nvram_directory ${steam}/emu/mame/nvram \
      -diff_directory ${steam}/emu/mame/diff \
      -state_directory ${steam}/emu/mame/sta \
      -snapshot_directory ${steam}/emu/mame/snap "$@"
  '';

  # nixpkgs sets meta.mainProgram to "xnp21kai" but every binary in the package
  # is _sdl2 suffixed, so there is nothing by that name to run. np21kai is the
  # PC-9821 target, which is what the mid-90s VNs expect.
  #
  # It renders its own menus with SDL_ttf and exits outright if default.ttf
  # isn't sitting next to its config, so hand it a face rather than making that
  # a manual step. This only fixes the menus: font.c falls back to generating
  # font.tmp from that face, but the generated kanji come out as '?', so
  # readable Japanese still needs a real bios.rom + font.rom in $cfg.
  # -c points every writable path (np2rc, sav/, font.tmp, default.ttf) at
  # /mnt/steam the way mame's flags above do, rather than a .config symlink.
  np2kai = pkgs.writeShellScriptBin "np2kai" ''
    cfg=${steam}/emu/np2kai
    mkdir -p "$cfg"
    [ -e "$cfg/np2rc" ] || : > "$cfg/np2rc"
    [ -e "$cfg/default.ttf" ] || ln -s \
      ${pkgs.noto-fonts-cjk-sans}/share/fonts/opentype/noto-cjk/NotoSansCJK-VF.otf.ttc \
      "$cfg/default.ttf"
    exec ${pkgs.np2kai}/bin/xnp21kai_sdl2 -c "$cfg/np2rc" "$@"
  '';

  # TeknoParrot is .NET/WPF, so wine. The prefix is mutable app data (TP
  # self-updates), hence a plain path rather than a derivation. D: in that
  # prefix is mapped to /mnt/steam/games, which is what the game profiles
  # point at.
  teknoparrot = pkgs.writeShellScriptBin "teknoparrot" ''
    export WINEPREFIX=${steam}/emu/teknoparrot/prefix
    export WINEARCH=win64
    cd "$WINEPREFIX/drive_c/TeknoParrot"
    exec ${pkgs.wineWowPackages.stable}/bin/wine TeknoParrotUi.exe "$@"
  '';

  # WoW's own prefix, installed off the windows guest same as Adobe.
  wow = pkgs.writeShellScriptBin "wow" ''
    export WINEPREFIX=${steam}/wine
    export WINEARCH=win64
    cd "$WINEPREFIX/drive_c/WoW"
    exec ${pkgs.wineWowPackages.stable}/bin/wine Wow.exe "$@"
  '';
in
{
  home.packages = [
    rpcs3
    pkgs.pcsx2
    pkgs.simple64
    pkgs.mednafen
    np2kai
    duckstation
    mame
    teknoparrot
    wow

    # G920: rotation range, FFB gain, centring. Pairs with the udev rules
    # services.udev.packages pulls out of this same package.
    pkgs.oversteer

    # wheel/pad triage
    pkgs.linuxConsoleTools
    pkgs.sdl-jstest
    pkgs.mangohud
  ];

  # Emulator profiles are on /mnt/steam - out-of-store symlinks so the
  # emulators can write back into them.
  home.file.".config/rpcs3".source = link "${steam}/emu/rpcs3";
  home.file.".config/PCSX2".source = link "${steam}/emu/pcsx2";
  home.file.".local/share/duckstation".source = link "${steam}/emu/duckstation";
  home.file.".local/share/simple64".source = link "${steam}/emu/simple64";

  # pcsx2, dolphin and simple64 ship .desktop files of their own; the
  # wrappers above are bare scripts, so rofi -show drun only sees them if the
  # entry is written here. Exec is the store path, not the name, so the
  # launcher does not depend on PATH.
  xdg.desktopEntries = {
    np2kai = {
      name = "Neko Project 21/W kai";
      genericName = "PC-9821 emulator";
      exec = "${np2kai}/bin/np2kai";
      categories = [ "Game" "Emulator" ];
    };
    mame = {
      name = "MAME";
      genericName = "Arcade emulator";
      exec = "${mame}/bin/mame";
      categories = [ "Game" "Emulator" ];
    };
    duckstation = {
      name = "DuckStation";
      genericName = "PlayStation emulator";
      exec = "${duckstation}/bin/duckstation";
      categories = [ "Game" "Emulator" ];
    };
    rpcs3 = {
      name = "RPCS3";
      genericName = "PlayStation 3 emulator";
      exec = "${rpcs3}/bin/rpcs3";
      categories = [ "Game" "Emulator" ];
    };
    teknoparrot = {
      name = "TeknoParrot";
      genericName = "Arcade loader under wine";
      exec = "${teknoparrot}/bin/teknoparrot";
      categories = [ "Game" "Emulator" ];
    };
    wow = {
      name = "World of Warcraft";
      exec = "${wow}/bin/wow";
      categories = [ "Game" ];
    };
  };
}
