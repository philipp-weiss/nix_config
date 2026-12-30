{ ... }:
{
  # Keep the agent and Rust packages after the Home Manager defaults.
  imports = [
    ./shell.nix
    ./ssh.nix
    ./rust.nix
    ./agents.nix
    ./vscode.nix
  ];

  programs.git = {
    enable = true;
    settings = {
      user.name = "Philipp Weiss";
      user.email = "philipp@pweiss.org";
      init.defaultBranch = "main";
    };
  };

  home.stateVersion = "25.11";
}
