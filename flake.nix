{
  description = "Nix + Home Manager configs for laptop, desktop, and NixOS mini hosts";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    agent-orchestrator = {
      url = "file+https://github.com/OrchestratorInc/agent-orchestrator/releases/download/v0.14.8/agent-orchestrator-linux-x64.AppImage";
      flake = false;
    };
    ocmonitor = {
      url = "file+https://files.pythonhosted.org/packages/source/o/opencode-monitor/opencode_monitor-1.0.6.tar.gz";
      flake = false;
    };
    engram-bin = {
      url = "file+https://github.com/Gentleman-Programming/engram/releases/download/v3.7.2/engram_3.7.2_linux_amd64.tar.gz";
      flake = false;
    };
    engram-plugin = {
      url = "file+https://raw.githubusercontent.com/Gentleman-Programming/engram/v3.7.2/plugin/opencode/engram.ts";
      flake = false;
    };
    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixgl = {
      url = "github:nix-community/nixGL";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    opencode = {
      url = "github:anomalyco/opencode?ref=v2.6.7";
    };
    nvim-config = {
      url = "github:coutug/nvim";
      flake = false;
    };
    backend-wezterm = {
      url = "github:smart-splits-nvim/backend-wezterm";
      flake = false;
    };
    sync-panes = {
      url = "github:annie444/sync-panes.wez";
      flake = false;
    };
    skills-mattpocock = {
      url = "github:coutug/skills-mattpocock";
      flake = false;
    };
    skills-cursor = {
      url = "github:cursor/plugins";
      flake = false;
    };
    skills-anthropic = {
      url = "github:anthropics/skills";
      flake = false;
    };
    skills-vercel = {
      url = "github:vercel-labs/agent-skills";
      flake = false;
    };
    skills-supabase = {
      url = "github:supabase/agent-skills";
      flake = false;
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    k0s-nix = {
      url = "github:nix-community/k0s-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      nixpkgs,
      agent-orchestrator,
      home-manager,
      nixgl,
      sops-nix,
      opencode,
      nvim-config,
      backend-wezterm,
      sync-panes,
      skills-mattpocock,
      skills-cursor,
      skills-anthropic,
      skills-vercel,
      skills-supabase,
      disko,
      k0s-nix,
      self,
      ...
    }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
        overlays = [ nixgl.overlay ];
      };
      lock = builtins.fromJSON (builtins.readFile ./flake.lock);
      url = name: lock.nodes.${lock.nodes.root.inputs.${name}}.locked.url;
      engramArgs = {
        inherit pkgs;
        binaryUrl = url "engram-bin";
        pluginUrl = url "engram-plugin";
        archive = self.inputs.engram-bin;
        plugin = self.inputs.engram-plugin;
      };
      engramRelease = import ./home/programs/engram.nix engramArgs;
      ocmonitor = import ./home/programs/ocmonitor.nix {
        inherit pkgs;
        archive = self.inputs.ocmonitor;
        filename = baseNameOf (url "ocmonitor");
      };
      opencodeSkillSources = {
        inherit
          skills-mattpocock
          skills-cursor
          skills-anthropic
          skills-vercel
          skills-supabase
          ;
      };
      mkProfileTest =
        profile:
        let
          real = self.homeConfigurations.${profile};
          # Only SOPS inputs and identity change. Production secrets never enter the guest.
          fixture = import ./tests/sops-fixture.nix { inherit pkgs; };
          testProfile = real.extendModules {
            modules = [
              (
                { lib, ... }:
                {
                  sops.age.keyFile = lib.mkForce "/home/gabriel/.config/sops/age/keys.txt";
                  sops.secrets = lib.mapAttrs (_: secret: {
                    sopsFile = lib.mkForce (
                      if secret.format == "yaml" then fixture + "/kubeconfig.yaml" else fixture + "/opencode.binary"
                    );
                  }) real.config.sops.secrets;
                }
              )
            ];
          };
          syntax = import ./tests/profile-syntax.nix { inherit pkgs profile; };
          smoke = import ./tests/nspawn-smoke.nix { inherit pkgs; };
          activation = import ./tests/profile-activation.nix {
            inherit
              pkgs
              profile
              real
              testProfile
              fixture
              smoke
              ;
          };
        in
        pkgs.runCommand "test-${profile}"
          {
            inherit syntax activation smoke;
            production = real.activationPackage;
          }
          ''
            echo "${profile}: syntax: $syntax"
            echo "${profile}: production activation package: $production"
            echo "${profile}: nspawn runner: $smoke"
            echo "${profile}: nspawn activation: $activation"
            touch "$out"
          '';
    in
    {
      checks.${system}.engram = import ./tests/engram.nix engramArgs;
      homeConfigurations = {
        laptop = home-manager.lib.homeManagerConfiguration {
          inherit pkgs;
          extraSpecialArgs = {
            inherit
              nixgl
              agent-orchestrator
              engramRelease
              ocmonitor
              sops-nix
              opencode
              nvim-config
              backend-wezterm
              sync-panes
              opencodeSkillSources
              ;
          };
          modules = [
            ./home/laptop.nix
          ];
        };
        desktop = home-manager.lib.homeManagerConfiguration {
          inherit pkgs;
          extraSpecialArgs = {
            inherit
              nixgl
              agent-orchestrator
              engramRelease
              ocmonitor
              sops-nix
              opencode
              nvim-config
              backend-wezterm
              sync-panes
              opencodeSkillSources
              ;
          };
          modules = [
            ./home/desktop.nix
          ];
        };
      };

      packages = {
        ${system} = {
          inherit (k0s-nix.packages.${system}) k0s;
          test-laptop = mkProfileTest "laptop";
          test-desktop = mkProfileTest "desktop";
        };
      };

      nixosConfigurations = {
        nixos-mini1 = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          modules = [
            disko.nixosModules.disko
            ./hosts/nixos-mini1/configuration.nix
            ./hosts/nixos-mini1/hardware-configuration.nix
            k0s-nix.nixosModules.default
            home-manager.nixosModules.home-manager
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.extraSpecialArgs = { inherit sops-nix k0s-nix; };
              home-manager.users.gabriel = ./home/server.nix;
            }
          ];
          specialArgs = { inherit k0s-nix sops-nix; };
        };

        nixos-mini2 = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          modules = [
            disko.nixosModules.disko
            ./hosts/nixos-mini2/configuration.nix
            ./hosts/nixos-mini2/hardware-configuration.nix
            k0s-nix.nixosModules.default
            home-manager.nixosModules.home-manager
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.extraSpecialArgs = { inherit sops-nix k0s-nix; };
              home-manager.users.gabriel = ./home/server.nix;
            }
          ];
          specialArgs = { inherit k0s-nix sops-nix; };
        };

        nixos-mini3 = nixpkgs.lib.nixosSystem {
          system = "x86_64-linux";
          modules = [
            disko.nixosModules.disko
            ./hosts/nixos-mini3/configuration.nix
            k0s-nix.nixosModules.default
          ]
          ++ nixpkgs.lib.optionals (builtins.pathExists ./hosts/nixos-mini3/hardware-configuration.nix) [
            ./hosts/nixos-mini3/hardware-configuration.nix
          ]
          ++ [
            home-manager.nixosModules.home-manager
            {
              home-manager.useGlobalPkgs = true;
              home-manager.useUserPackages = true;
              home-manager.extraSpecialArgs = { inherit sops-nix k0s-nix; };
              home-manager.users.gabriel = ./home/server.nix;
            }
          ];
          specialArgs = { inherit k0s-nix sops-nix; };
        };
      };
    };
}
