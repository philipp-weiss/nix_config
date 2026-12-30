{ pkgs, unstable, config, lib, ... }:
let
  context = path: config.lib.file.mkOutOfStoreSymlink
    "${config.home.homeDirectory}/.agents/${path}";
in
{
  imports = [ ./vscode.nix ];

  programs.zsh = {
    enable = true;
    autosuggestion.enable = true;
    syntaxHighlighting.enable = true;
  };

  programs.starship = {
    enable = true;
    enableZshIntegration = true;
  };

  programs.fzf = {
    enable = true;
    enableZshIntegration = true;
  };

  programs.tmux = {
    enable = true;
    mouse = true;
    baseIndex = 1;
    keyMode = "vi";
    historyLimit = 10000;
    extraConfig = ''
      set -g set-clipboard on
    '';
  };

  programs.git = {
    enable = true;
    settings = {
      user.name = "Philipp Weiss";
      user.email = "philipp@pweiss.org";
      init.defaultBranch = "main";
    };
  };

  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    # WireGuard VPN IPs; both hosts must be reachable on wg0.
    settings = {
      nuc = {
        hostname = "10.42.0.2";
        user = "root";
        identityFile = "~/.ssh/id_ed25519_sk";
      };
      bastion = {
        hostname = "10.42.0.1";
        user = "root";
        identityFile = "~/.ssh/id_ed25519_sk";
      };
    };
  };

  home.packages = [
    unstable.claude-code
    unstable.codex
    pkgs.bubblewrap
    unstable.herdr
    unstable.pi-coding-agent
    pkgs.python3
    pkgs.gcc
    pkgs.rustc
    pkgs.cargo
    pkgs.clippy
    pkgs.rustfmt
    pkgs.rust-analyzer
  ];

  home.file.".pi/agent/extensions/herdr-agent-state.ts".source =
    pkgs.runCommand "herdr-agent-state.ts" { } ''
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

  # rust-analyzer needs the standard library's source code to understand `std`.
  # nixpkgs' rustc doesn't include it, so point rust-analyzer at it here.
  home.sessionVariables.RUST_SRC_PATH = "${pkgs.rustPlatform.rustLibSrc}";

  # Keep private instructions and memory outside the Nix store.
  home.file.".claude/CLAUDE.md".source = context "AGENTS.md";
  home.file.".codex/AGENTS.md".source = context "AGENTS.md";
  home.file.".claude/projects/-home-nixos-nix-config/memory".source =
    context "projects/nix_config/memory";

  home.stateVersion = "25.11";
}
