{ config, lib, ... }:
let
  # out-of-store, so agents and I can edit it live and drift shows in git
  agents = config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/nixfiles/priv/AGENTS.md";
in {
  home.file = lib.genAttrs [
    ".claude/CLAUDE.md"
    ".claude-max/CLAUDE.md"
    ".codex/AGENTS.md"
    ".config/opencode/AGENTS.md"
  ] (_: { source = agents; });
}
