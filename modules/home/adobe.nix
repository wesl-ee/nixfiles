# Adobe CC under wine - divinity only.
#
# The apps came off the windows guest already installed and activated; the
# prefix at /mnt/steam/apps/wine-adobe symlinks their program dirs in rather
# than duplicating 10G. Two things make them actually start:
#
#   - Adobe Desktop Service must be running, otherwise Photoshop dies with
#     "unable to communicate with Creative Cloud Desktop" even fully offline.
#   - VulcanControl (the PS<->LR handoff bus) asserts under wine, so it is
#     disabled; nothing else here uses it.
#
# Y: in the prefix points at the NAS, so the Lightroom catalogue's stored
# Y:\img\dcim\raw\... paths resolve with no relinking.
{ config, lib, pkgs, ... }:
let
  prefix = "/mnt/steam/apps/wine-adobe";
  wine = "${pkgs.wineWowPackages.stable}/bin/wine";

  app = { name, dir, exe, needsNas ? false }: pkgs.writeShellScriptBin name ''
    export WINEPREFIX=${prefix}
    export WINEARCH=win64
    export WINEDLLOVERRIDES="VulcanControl,VulcanMessage5,AdobeCrashReporter="
    ${lib.optionalString needsNas ''
      # /mnt/my-cloud is noauto; without it Y: is dead and the catalogue marks
      # every photo offline. Bail rather than let that happen.
      if ! ${pkgs.util-linux}/bin/mountpoint -q /mnt/my-cloud; then
        echo "${name}: /mnt/my-cloud not mounted - Y: will not resolve." >&2
        echo "  sudo systemctl start mnt-my\\x2dcloud.mount" >&2
        exit 1
      fi
    ''}
    ads="$WINEPREFIX/drive_c/Program Files (x86)/Common Files/Adobe/Adobe Desktop Common/ADS"
    if ! ${pkgs.procps}/bin/pgrep -f "Adobe Desktop Service.exe" > /dev/null; then
      ( cd "$ads" && ${wine} "Adobe Desktop Service.exe" > /dev/null 2>&1 & )
      sleep 20
    fi

    cd "$WINEPREFIX/drive_c/Program Files/Adobe/${dir}"
    exec ${wine} ${exe} "$@"
  '';

  apps = {
    lightroom = app {
      name = "lightroom";
      dir = "Adobe Lightroom Classic";
      exe = "Lightroom.exe";
      needsNas = true;
    };
    photoshop = app {
      name = "photoshop";
      dir = "Adobe Photoshop 2023";
      exe = "Photoshop.exe";
    };
    premiere = app {
      name = "premiere";
      dir = "Adobe Premiere Pro 2022";
      exe = "Adobe\\ Premiere\\ Pro.exe";
    };
  };
in
{
  home.packages = lib.attrValues apps;

  # named apps above rather than an inline list so drun has something to point
  # Exec at
  xdg.desktopEntries = {
    lightroom = {
      name = "Lightroom Classic";
      exec = "${apps.lightroom}/bin/lightroom";
      categories = [ "Graphics" "Photography" ];
    };
    photoshop = {
      name = "Photoshop 2023";
      exec = "${apps.photoshop}/bin/photoshop";
      categories = [ "Graphics" "RasterGraphics" ];
    };
    premiere = {
      name = "Premiere Pro 2022";
      exec = "${apps.premiere}/bin/premiere";
      categories = [ "AudioVideo" "Video" ];
    };
  };
}
