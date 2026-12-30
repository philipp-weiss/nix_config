{
  description = "NixOS configurations for nuc, bastion and wsl";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-parts.url = "github:hercules-ci/flake-parts";
    treefmt-nix.follows = "agenix-rekey/treefmt-nix";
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

  outputs =
    inputs@{
      self,
      nixpkgs,
      nixpkgs-unstable,
      flake-parts,
      disko,
      agenix,
      agenix-rekey,
      nixos-wsl,
      home-manager,
      ...
    }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [ "x86_64-linux" ];

      imports = [
        agenix-rekey.flakeModule
        inputs.treefmt-nix.flakeModule
      ];

      perSystem =
        {
          config,
          pkgs,
          system,
          ...
        }:
        {
          treefmt = {
            projectRootFile = "flake.nix";
            settings.global.excludes = [ "hosts/*/hardware-configuration.nix" ];
            programs = {
              nixfmt = {
                enable = true;
                package = pkgs.nixfmt;
              };
              shfmt.enable = true;
              shellcheck.enable = true;
            };
            settings.formatter = {
              shfmt.includes = [ "deploy" ];
              shellcheck.includes = [ "deploy" ];
            };
          };

          checks.healthcheck = config.packages.healthcheck;
          # Keep linting read-only so formatting never drops bindings or rewrites modules.
          checks.nix-lint =
            pkgs.runCommand "nix-lint"
              {
                nativeBuildInputs = [
                  pkgs.deadnix
                  pkgs.statix
                ];
              }
              ''
                cd ${self}
                deadnix --fail . --exclude hosts/*/hardware-configuration.nix
                statix check .
                touch "$out"
              '';

          # NUC installer ISO with the r8125 driver
          packages.isoImage =
            (nixpkgs.lib.nixosSystem {
              inherit system;
              modules = [
                "${nixpkgs}/nixos/modules/installer/cd-dvd/installation-cd-minimal.nix"
                {
                  boot.extraModulePackages = [ pkgs.linuxPackages.r8125 ];
                  boot.supportedFilesystems = [ "zfs" ];

                  # Include the checkout on the installer ISO
                  environment.etc."nixos-config".source = ./.;

                  environment.systemPackages = with pkgs; [ git ];
                }
              ];
            }).config.system.build.isoImage;

          # Post-upgrade smoke test. Host-aware: dispatches on hostname, so the
          # same package works on nuc, bastion and wsl.
          #   nix run github:philipp-weiss/nix_config/deploy#healthcheck
          packages.healthcheck = pkgs.writeShellApplication {
            name = "healthcheck";
            # Only what the hosts lack: jq and openssl are in neither system
            # path. systemctl/journalctl/zpool are deliberately NOT pinned here
            # — they must come from the running system, which inheritPath keeps.
            runtimeInputs = with pkgs; [
              curl
              jq
              openssl
              iproute2
              wireguard-tools
            ];
            # The script reports failures through its own counters and exit code.
            # errexit (the default) would abort on the first failing check
            # instead of recording it and moving on.
            bashOptions = [
              "nounset"
              "pipefail"
            ];
            text = builtins.readFile ./scripts/healthcheck.sh;
          };

          agenix-rekey.nixosConfigurations = self.nixosConfigurations;

          # `nix develop` provides the `agenix` CLI from agenix-rekey
          devShells.default = pkgs.mkShell {
            packages = [
              config.agenix-rekey.package
              config.treefmt.build.wrapper
              pkgs.deadnix
              pkgs.statix
              pkgs.shellcheck
              pkgs.shfmt
              pkgs.nixfmt
            ];
          };
        };

      flake.nixosConfigurations =
        let
          system = "x86_64-linux";
          unstable = import nixpkgs-unstable {
            inherit system;
            config.allowUnfree = true;
          };
          mkHost =
            modules:
            nixpkgs.lib.nixosSystem {
              inherit system;
              specialArgs = { inherit inputs unstable; };
              modules = [
                agenix.nixosModules.default
                agenix-rekey.nixosModules.default
                ./modules/common.nix
              ]
              ++ modules;
            };
        in
        {
          nuc = mkHost [
            disko.nixosModules.disko
            ./hosts/nuc
          ];

          bastion = mkHost [ ./hosts/bastion ];

          wsl = mkHost [
            nixos-wsl.nixosModules.default
            home-manager.nixosModules.home-manager
            ./hosts/wsl
          ];
        };
    };
}
