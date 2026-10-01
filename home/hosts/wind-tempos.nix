{ config, lib, pkgs, ... }:
let
  # Hinge, not accelerometer: /run/hinge-mode comes from the hinge-mode
  # service in hosts/wind-tempos.nix. Tent (past 180, short of flat) flips the
  # panel, tablet turns it portrait. Past 180 the keyboard faces away or down,
  # so it and the touchpad are off. Pen + finger are re-mapped after every
  # turn so they keep tracking eDP-1 rather than the whole screen.
  rotate = pkgs.writeShellScript "rotate" ''
    export PATH=${lib.makeBinPath [ pkgs.xorg.xrandr pkgs.xorg.xinput pkgs.inotify-tools pkgs.gnugrep pkgs.gnused pkgs.coreutils ]}
    remap() {
      xinput list --name-only | grep Wacom | while read -r dev; do
        xinput map-to-output "$dev" eDP-1
      done
    }
    # xinput lists disabled devices with a "∼ " prefix
    inputs() {
      xinput list --name-only | sed 's/^∼ //' | grep -E 'AT Translated Set 2 keyboard|06CB:CDDD (Touchpad|Mouse)' | while read -r dev; do
        xinput "$1" "$dev"
      done
    }
    { echo; inotifywait -mq -e close_write /run/hinge-mode; } | while read -r _; do
      m=$(cat /run/hinge-mode 2>/dev/null || echo laptop)
      [ "$m" = "$last" ] && continue
      case $m in
        tent) r=inverted ;;
        tablet) r=right ;;
        *) r=normal ;;
      esac
      xrandr --output eDP-1 --rotate $r
      remap
      inputs "$([ "$m" = laptop ] && echo enable || echo disable)"
      last=$m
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
      Description = "Rotate eDP-1 and toggle inputs by hinge mode";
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
