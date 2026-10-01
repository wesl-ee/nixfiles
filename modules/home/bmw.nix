# BMW diagnostics under wine - wind-tempos only. See doc/bmw-diag.txt.
#
# The prefix is mutable (INPA/NCS write config and traces into their own
# dirs), so `bmw-setup` builds it once from the archives in ~/bmw rather than
# this being a derivation - same reasoning as teknoparrot in gaming.nix.
#
# Both cables are FTDI. ftdi_sio exposes them as /dev/ttyUSB0 and com1 in the
# prefix points there; EDIABAS.INI/obd.ini in the BimmerGeeks set already say
# STD:OBD on Com1. Latency timer is pinned to 1 by udev in the host file.
{ config, lib, pkgs, ... }:
let
  prefix = "${config.home.homeDirectory}/.local/share/wine-bmw";
  src = "${config.home.homeDirectory}/bmw";
  wine = "${pkgs.wineWowPackages.stable}/bin/wine";

  env = ''
    export WINEPREFIX=${prefix}
    export WINEARCH=win32
    export WINEDEBUG=-all
  '';

  # BimmerGeeks' Install Instructions.txt, steps 1-8
  setup = pkgs.writeShellScriptBin "bmw-setup" ''
    set -eu
    ${env}
    export PATH=${lib.makeBinPath [ pkgs.wineWowPackages.stable pkgs.winetricks pkgs.p7zip pkgs.unrar pkgs.unzip pkgs.coreutils ]}:$PATH
    [ -e "$WINEPREFIX" ] && { echo "bmw-setup: $WINEPREFIX exists, remove it to rebuild" >&2; exit 1; }

    tmp=$(mktemp -d)
    trap 'rm -rf "$tmp"' EXIT
    unzip -q "${src}/BimmerGeeks Standard Tools.zip" -d "$tmp"
    7z x -y -o"$tmp" "$tmp/BimmerGeeks Standard Tools/BimmerGeeks Standard Tools.7z" > /dev/null
    bg="$tmp/BimmerGeeks Standard Tools"

    # no mono/gecko: their install prompt blocks a headless run, nothing here is .NET
    WINEDLLOVERRIDES="mscoree,mshtml=" wineboot -i
    winetricks -q vb6run mfc42
    c="$WINEPREFIX/drive_c"

    # St212 refuses anything but NT4/XP Pro.
    # Inno Setup: no tasks = no backup/restore, no icons. It still asks to
    # confirm skipping the backup in a box /SUPPRESSMSGBOXES misses: OK it.
    winetricks -q winxp
    wine "$bg/St212.exe" /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /TASKS=""
    wineserver -w

    for d in EC-APPS EDIABAS NCSEXPER; do
      rm -rf "$c/$d"
      cp -r "$bg/$d" "$c/$d"
    done
    # older OBD.dll builds look for obd.ini next to win.ini
    cp "$c/EDIABAS/Bin/obd.ini" "$c/windows/"

    cp "$bg"/OCX/* "$c/windows/system32/"
    for o in mscomctl.ocx msflxgrd.ocx comdlg32.ocx; do
      wine regsvr32 /s "C:\\windows\\system32\\$o"
    done

    # not a dosdevices symlink: mountmgr rebuilds those on every prefix start,
    # ttyS0-3 -> COM1-4, which leaves EDIABAS spinning on a phantom ttyS0
    wine reg add 'HKLM\Software\Wine\Ports' /v COM1 /d /dev/ttyUSB0 /f

    # portable exe, no installer needed
    mkdir -p "$c/BMWScanner"
    unrar e -o+ -inul "${src}/BMWScan140.rar" BMWScan140.exe bmwscan.ini "$c/BMWScanner/"

    wineserver -w
    echo "bmw-setup: done, prefix at $WINEPREFIX"
  '';

  app = name: dir: exe: pkgs.writeShellScriptBin name ''
    ${env}
    export WINEPATH='C:\EDIABAS\Bin'
    cd "$WINEPREFIX/drive_c/${dir}"
    # INPA's loader never paints as a bare X11 window under awesome; inside a
    # wine virtual desktop it does. Same for the rest, for one consistent frame.
    exec ${wine} explorer /desktop=${name},1280x800 ${exe} "$@"
  '';

  apps = {
    inpa = app "inpa" "EC-APPS/INPA/BIN" "INPALOAD.exe";
    tool32 = app "tool32" "EDIABAS/Bin" "Tool32.exe";
    ncsexpert = app "ncsexpert" "NCSEXPER/BIN" "NCSEXPER.exe";
    bmwscanner = app "bmwscanner" "BMWScanner" "BMWScan140.exe";
  };
in
{
  home.packages = [ setup ] ++ lib.attrValues apps;

  xdg.desktopEntries = lib.mapAttrs (bin: name: {
    inherit name;
    exec = "${apps.${bin}}/bin/${bin}";
    categories = [ "Utility" ];
  }) {
    inpa = "INPA";
    tool32 = "Tool32";
    ncsexpert = "NCSExpert";
    bmwscanner = "BMW Scanner 1.4.0";
  };
}
