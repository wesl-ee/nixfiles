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

  home.stateVersion = "22.05";
}
