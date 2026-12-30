{
  pkgs,
  unstable,
  config,
  lib,
  ...
}:
let
  context = path: config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.agents/${path}";
in
{
  home.packages = lib.mkAfter [
    unstable.claude-code
    unstable.codex
    pkgs.bubblewrap
    unstable.herdr
    unstable.pi-coding-agent
  ];

  home.file.".pi/agent/extensions/herdr-agent-state.ts".source =
    pkgs.runCommand "herdr-agent-state.ts" { }
      ''
        export HOME="$TMPDIR"
        export PI_CODING_AGENT_DIR="$HOME/.pi/agent"
        mkdir -p "$PI_CODING_AGENT_DIR"
        ${unstable.herdr}/bin/herdr integration install pi
        cp "$PI_CODING_AGENT_DIR/extensions/herdr-agent-state.ts" "$out"
      '';

  # Let Herdr merge hooks into the agents' writable settings files.
  home.activation.herdrHooks = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${unstable.herdr}/bin/herdr integration install codex
    run ${unstable.herdr}/bin/herdr integration install claude
  '';

  # Keep private instructions and memory outside the Nix store.
  home.file.".claude/CLAUDE.md".source = context "AGENTS.md";
  home.file.".codex/AGENTS.md".source = context "AGENTS.md";
  home.file.".claude/projects/-home-nixos-nix-config/memory".source =
    context "projects/nix_config/memory";
}
