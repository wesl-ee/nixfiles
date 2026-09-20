# Shared NixOS config for every host, headless ones included.
{ pkgs, ... }:
{
  users.users.wesl-ee = {
    isNormalUser = true;
    shell = pkgs.zsh;
    extraGroups = [ "wheel" "video" "dialout" "uucp" ];
  };

  programs.zsh.enable = true;

  time.timeZone = "US/Eastern";

  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  nix.settings.download-buffer-size = 524288000; # 500 MiB
  nixpkgs.config.allowUnfree = true;
}
