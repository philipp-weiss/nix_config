{
  config,
  lib,
  inputs,
  pkgs,
  unstable,
  ...
}:
let
  agentFlags = [
    "--accept-dns=false"
    "--accept-routes=false"
    "--advertise-routes="
    "--advertise-exit-node=false"
    "--ssh=false"
    "--shields-up"
  ];
  tailscale = lib.getExe config.services.tailscale.package;
  jq = lib.getExe pkgs.jq;
  agentEnroll = pkgs.writeShellScriptBin "agent-enroll" ''
    set -euo pipefail
    state=$(${tailscale} status --json | ${jq} -er .BackendState)
    case "$state" in
      Running) echo "Already connected. Check tailscale status."; exit 0 ;;
      NeedsLogin) ;;
      *) echo "Unexpected Tailscale state: $state. Check tailscale status." >&2; exit 1 ;;
    esac
    sudo -v
    key=$("$HOME/agent-infra/agent-ssh" control \
      'sudo -n headscale preauthkeys create --tags tag:workstation --expiration 5m -o json' |
      ${jq} -er '.key | select(type == "string" and length > 0)')
    printf '%s' "$key" | sudo -n ${tailscale} up --auth-key=file:/dev/stdin \
      --login-server=https://headscale.pweiss.org \
      ${lib.escapeShellArgs agentFlags}
  '';
in
{
  imports = [ ../../modules/wireguard-spoke.nix ];

  wsl.enable = true;
  wsl.defaultUser = "nixos";
  networking.hostName = "wsl";
  # WSL otherwise overwrites /etc/hosts at boot, which would clobber the
  # WireGuard peer entries in modules/common.nix.
  wsl.wslConf.network.generateHosts = false;

  # Keep the agent network separate from the personal wg0 spoke.
  services.tailscale = {
    enable = true;
    openFirewall = false;
    useRoutingFeatures = "none";
    extraSetFlags = agentFlags;
  };

  programs.zsh.enable = true;
  programs.zsh.loginShellInit = "cd ~";
  users.users.nixos.shell = pkgs.zsh;

  # USB/IP support so usbipd-win on Windows can attach devices (e.g. YubiKey).
  # `usbipd attach` needs modprobe (kmod) to load vhci_hcd from the WSL kernel.
  environment.systemPackages = with pkgs; [
    agentEnroll
    kmod
    linuxPackages.usbip
    usbutils
    # VS Code Remote-WSL shells out to wget to fetch its server tarball into
    # ~/.vscode-server and aborts with "'wget' not installed" without it.
    wget
    # Bubblewrap sandbox for coding agents, scoped to one project directory.
    # WSL links /etc/resolv.conf to /mnt/wsl/resolv.conf, but the script only
    # exposes link targets below /run, which leaves the sandbox without DNS.
    (inputs.agent-sandbox.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs (old: {
      buildCommand = old.buildCommand + ''
        substituteInPlace $out/share/agent-sandbox/sandbox.sh \
          --replace-fail '$resolv == /run/*' '$resolv == @(/run|/mnt/wsl)/*'
      '';
    }))
  ];

  # That server ships its own dynamically-linked node, which looks for the
  # glibc loader at /lib64/ld-linux-x86-64.so.2 — on NixOS that path is a stub
  # that only prints an error. nix-ld puts a real loader there so foreign
  # binaries like the VS Code server can run.
  programs.nix-ld.enable = true;

  # sshd is enabled solely so NixOS provisions an SSH host key for
  # agenix-rekey to target. We never want inbound SSH on WSL itself.
  services.openssh = {
    enable = true;
    openFirewall = false;
  };

  age.rekey.hostPubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMKbqoE+0wANUEFWl41DIrO0yvQdsu1BUzQaDubdhaJq";

  # YubiKey: pcscd for PIV (used by age-plugin-yubikey) + udev rules for device access.
  services.pcscd.enable = true;
  # NixOS-WSL disables services.udev by default; re-enable so rules below get installed.
  services.udev.enable = true;
  services.udev.packages = [ pkgs.yubikey-personalization ];
  # FIDO2/U2F over hidraw — required for ssh-keygen -t ed25519-sk and SSH auth.
  services.udev.extraRules = ''
    KERNEL=="hidraw*", SUBSYSTEM=="hidraw", ATTRS{idVendor}=="1050", MODE="0660", GROUP="users", TAG+="uaccess"
  '';

  home-manager.useGlobalPkgs = true;
  home-manager.useUserPackages = true;
  home-manager.extraSpecialArgs = { inherit unstable; };
  home-manager.users.nixos = import ../../home/common.nix;

  system.stateVersion = "25.11";
}
