# Router, kept lean - no base.nix (lsps, gpg, pass, claude-code).
{ ... }:
{
  home.username = "wesl-ee";
  home.homeDirectory = "/home/wesl-ee";

  programs.zsh = {
    enable = true;
    initContent = ''
      export PROMPT='%n@%m %2~ %(!.#.>) '
      export EDITOR=nvim
    '';
  };

  home.stateVersion = "26.11";
}
