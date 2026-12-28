{
  description = "NixOS Konfiguration für nuc und bastion";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    agenix-rekey = {
      url = "github:oddlama/agenix-rekey";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixos-wsl = {
      url = "github:nix-community/NixOS-WSL";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    agent-sandbox = {
      url = "github:oddlama/agent-sandbox";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
  };

  outputs = inputs@{ self, nixpkgs, nixpkgs-unstable, flake-parts, disko, agenix, agenix-rekey, nixos-wsl, home-manager, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [ "x86_64-linux" ];

      imports = [ agenix-rekey.flakeModule ];

      perSystem = { config, pkgs, system, ... }: {
        # Installer-ISO mit r8125 Treiber (für nuc)
        packages.isoImage = (nixpkgs.lib.nixosSystem {
          inherit system;
          modules = [
            "${nixpkgs}/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix"
            {
              boot.extraModulePackages = [ pkgs.linuxPackages.r8125 ];
              boot.supportedFilesystems = [ "zfs" ];

              # Konfiguration ist auf der ISO vorinstalliert
              environment.etc."nixos-config".source = ./.;

              environment.systemPackages = with pkgs; [ git ];
            }
          ];
        }).config.system.build.isoImage;

        # Post-upgrade smoke test. Host-aware: dispatches on hostname, so the
        # same package works on nuc, bastion and wsl.
        #   nix run github:philipp-weiss/nix_config#healthcheck
        packages.healthcheck = pkgs.writeShellApplication {
          name = "healthcheck";
          # Only what the hosts lack: jq and openssl are in neither system
          # path. systemctl/journalctl/zpool are deliberately NOT pinned here
          # — they must come from the running system, which inheritPath keeps.
          runtimeInputs = with pkgs; [ curl jq openssl iproute2 wireguard-tools ];
          # The script reports failures through its own counters and exit code.
          # errexit (the default) would abort on the first failing check
          # instead of recording it and moving on.
          bashOptions = [ "nounset" "pipefail" ];
          text = builtins.readFile ./scripts/healthcheck.sh;
        };

        agenix-rekey.nixosConfigurations = self.nixosConfigurations;

        # `nix develop` provides the `agenix` CLI from agenix-rekey
        devShells.default = pkgs.mkShell {
          packages = [ config.agenix-rekey.package ];
        };
      };

      flake.nixosConfigurations =
        let
          system = "x86_64-linux";
          unstable = import nixpkgs-unstable { inherit system; config.allowUnfree = true; };
        in {
          # NUC (Home Assistant, ZFS, restic client)
          nuc = nixpkgs.lib.nixosSystem {
            inherit system;
            modules = [
              disko.nixosModules.disko
              agenix.nixosModules.default
              agenix-rekey.nixosModules.default
              ./modules/common.nix
              ./hosts/nuc
            ];
          };

          # bastion (Hetzner VM: Vaultwarden, restic REST server, WireGuard hub)
          bastion = nixpkgs.lib.nixosSystem {
            inherit system;
            specialArgs = { inherit unstable; };
            modules = [
              agenix.nixosModules.default
              agenix-rekey.nixosModules.default
              ./modules/common.nix
              ./hosts/bastion
            ];
          };

          # wsl (NixOS-WSL dev machine)
          wsl = nixpkgs.lib.nixosSystem {
            inherit system;
            specialArgs = { inherit inputs unstable; };
            modules = [
              nixos-wsl.nixosModules.default
              agenix.nixosModules.default
              agenix-rekey.nixosModules.default
              home-manager.nixosModules.home-manager
              ./modules/common.nix
              ./hosts/wsl
            ];
          };
        };
    };
}
