# WoW 2.4.3 client under wine - divinity and wind-tempos.
# The prefix is mutable app data (WTF/, Interface/, realmlist), so it lives
# outside the store; hosts point wow.prefix at wherever theirs is.
{ config, lib, pkgs, ... }:
let
  wow = pkgs.writeShellScriptBin "wow" ''
    export WINEPREFIX=${config.wow.prefix}
    export WINEARCH=win64
    # via c: rather than drive_c - divinity's prefix keeps its C: in C/
    cd "$WINEPREFIX/dosdevices/c:/WoW"
    exec ${pkgs.wineWowPackages.stable}/bin/wine Wow.exe "$@"
  '';
in
{
  options.wow.prefix = lib.mkOption {
    type = lib.types.str;
    default = "${config.home.homeDirectory}/.local/share/wine-wow";
  };

  config = {
    home.packages = [ wow ];

    xdg.desktopEntries.wow = {
      name = "World of Warcraft";
      exec = "${wow}/bin/wow";
      categories = [ "Game" ];
    };
  };
}
