{ config, lib, pkgs, ... }:
{
  imports = [
    ../../modules/home/base.nix
    ../../modules/home/agents.nix
    ../../modules/home/desktop.nix
    ../../modules/home/workstation.nix
    ../../modules/home/mail.nix
    ../../modules/home/gaming.nix
    ../../modules/home/adobe.nix
    ../../modules/home/darktable.nix
    ../../modules/home/wow.nix
  ];

  wow.prefix = "/mnt/steam/wine";

  home.username = "wesl-ee";
  home.homeDirectory = "/home/wesl-ee";

  home.sessionPath = [
    "$HOME/.npm-global/bin"
    "$HOME/.foundry/bin"
    "$HOME/.local/bin"
  ];

  programs.git.userEmail = "w@wesl.ee";

  home.file."img/wp/bafkreif5hz3cqgzjm7onbuhzug5c2ltfitghdlvswfghwcppxi4ixdxuvu".source = builtins.fetchurl {
    url = "https://web.hooya.wesl.ee/cid-content/bafkreif5hz3cqgzjm7onbuhzug5c2ltfitghdlvswfghwcppxi4ixdxuvu";
    sha256 = "1bglis5kifpg15xlrcdjmrqwqi355qnvm8grs38dqrr93cl7cgmx";
  };

  # Chrome/GTK picker sidebar - NFS + steam mounts aren't auto-surfaced by GIO
  xdg.configFile."gtk-3.0/bookmarks".text = ''
    file:///mnt/my-cloud/img Cloud img
    file:///mnt/my-cloud my-cloud
    file:///mnt/public public
    file:///mnt/steam steam
  '';

  # Sleeps the two 1.0 base stations while SteamVR is closed. Each takes
  # 0x12, then 00 0000 to wake or 02 0001 to sleep, then the ID from its back
  # (also in vrserver.txt as LHB-…) little-endian, padded to 20 bytes.
  systemd.user.services.lighthouse = let
    lighthouse = pkgs.writeShellScript "lighthouse" ''
      case $1 in on) op=12000000 ;; off) op=12020001 ;; *) exit 2 ;; esac
      for s in AC:37:43:85:B5:48=21934c03 40:4E:36:B8:59:E2=92ffee65; do
        for _ in 1 2 3 4 5; do
          ${pkgs.bluez}/bin/gatttool -b ''${s%=*} -t public --char-write-req \
            -a 0x0035 -n $op''${s#*=}000000000000000000000000 && continue 2
          sleep 2
        done
        rc=1
      done
      exit ''${rc:-0}
    '';
  in {
    Unit.Description = "base stations follow SteamVR";
    Service = {
      # vrserver opens its log as it comes up; pidwait blocks until it exits
      ExecStart = pkgs.writeShellScript "lighthouse-follow" ''
        PATH=${lib.makeBinPath [ pkgs.procps pkgs.inotify-tools ]}
        up() { pgrep -x vrserver >/dev/null; }
        up || ${lighthouse} off
        while :; do
          until up; do
            inotifywait -qq -e open --include 'vrserver\.txt$' $HOME/.local/share/Steam/logs
          done
          ${lighthouse} on
          pidwait -x vrserver
          ${lighthouse} off
        done
      '';
      Restart = "always";
    };
    Install.WantedBy = [ "default.target" ];
  };

  home.stateVersion = "22.05";
}
