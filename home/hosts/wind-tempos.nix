{ config, lib, pkgs, ... }:
let
  # accelerometer -> panel rotation. Pen + finger are re-mapped after every
  # turn (and once at start) so they keep tracking eDP-1 rather than the whole
  # screen.
  rotate = pkgs.writeShellScript "rotate" ''
    export PATH=${lib.makeBinPath [ pkgs.xorg.xrandr pkgs.xorg.xinput pkgs.iio-sensor-proxy pkgs.gnugrep pkgs.gnused ]}
    remap() {
      xinput list --name-only | grep Wacom | while read -r dev; do
        xinput map-to-output "$dev" eDP-1
      done
    }
    remap
    monitor-sensor --accel | sed -un 's/.*orientation changed: //p' | while read -r o; do
      case $o in
        normal) r=normal ;;
        bottom-up) r=inverted ;;
        left-up) r=left ;;
        right-up) r=right ;;
        *) continue ;;
      esac
      xrandr --output eDP-1 --rotate $r
      remap
    done
  '';
in
{
  imports = [
    ../../modules/home/base.nix
    ../../modules/home/desktop.nix
    ../../modules/home/mail.nix
    ../../modules/home/wow.nix
    ../../modules/home/bmw.nix
  ];

  home.username = "wesl-ee";
  home.homeDirectory = "/home/wesl-ee";

  # fcitx5 env for the LightDM/awesome session, same as divinity
  xsession.enable = true;

  home.sessionPath = [ "$HOME/.npm-global/bin" ];

  programs.git.userEmail = "w@wesl.ee";

  home.packages = [
    pkgs.gimp
    pkgs.anki
    # tablet mode keyboard, drun-launched
    pkgs.onboard
  ];

  systemd.user.services.rotate = {
    Unit = {
      Description = "Auto-rotate eDP-1 from the accelerometer";
      PartOf = [ "graphical-session.target" ];
      After = [ "graphical-session.target" ];
    };
    Service = {
      ExecStart = "${rotate}";
      Restart = "on-failure";
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };

  # awesome's themes/wind-tempos/theme-dark.lua tiles this, same as divinity
  home.file."img/wp/bafkreif5hz3cqgzjm7onbuhzug5c2ltfitghdlvswfghwcppxi4ixdxuvu".source = builtins.fetchurl {
    url = "https://web.hooya.wesl.ee/cid-content/bafkreif5hz3cqgzjm7onbuhzug5c2ltfitghdlvswfghwcppxi4ixdxuvu";
    sha256 = "1bglis5kifpg15xlrcdjmrqwqi355qnvm8grs38dqrr93cl7cgmx";
  };

  xresources.properties."Xft.dpi" = "166";

  home.stateVersion = "26.11";
}
