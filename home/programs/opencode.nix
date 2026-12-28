{
  config,
  pkgs,
  opencode,
  lib,
  ...
}:
let
  ocmonitor = import ./ocmonitor.nix { inherit pkgs; };

  engramRelease = builtins.fromJSON (builtins.readFile ./engram-version.json);
  engramVersion = engramRelease.version;
  engram = pkgs.stdenvNoCC.mkDerivation {
    pname = "engram";
    version = engramVersion;
    src = pkgs.fetchurl {
      url = "https://github.com/Gentleman-Programming/engram/releases/download/v${engramVersion}/engram_${engramVersion}_linux_amd64.tar.gz";
      hash = engramRelease.binaryHash;
    };
    sourceRoot = ".";
    installPhase = ''
      install -Dm755 engram "$out/bin/engram"
    '';
    meta.platforms = [ "x86_64-linux" ];
  };
  engramPlugin = pkgs.fetchurl {
    url = "https://raw.githubusercontent.com/Gentleman-Programming/engram/v${engramVersion}/plugin/opencode/engram.ts";
    hash = engramRelease.pluginHash;
  };
  engramCommand = "${engram}/bin/engram";
  engramPluginSource = builtins.readFile engramPlugin;
  opencodeSecretsDir = ../../secrets/opencode;
  opencodeSecrets = builtins.readDir opencodeSecretsDir;
  opencodeSecretNames = builtins.filter (name: opencodeSecrets.${name} == "regular") (
    builtins.attrNames opencodeSecrets
  );
  mkOpencodeSecret = name: {
    name = "opencode/${name}";
    value = {
      sopsFile = opencodeSecretsDir + "/${name}";
      format = "binary";
      key = "";
      path = "${config.home.homeDirectory}/.config/opencode/${name}";
      mode = "0600";
    };
  };
  renderedConfig = pkgs.runCommandLocal "opencode-rendered-config" { } ''
    mkdir -p "$out"
    cp ${
      pkgs.writeText "opencode.jsonc" (
        builtins.replaceStrings [ "@ENGRAM_COMMAND@" ] [ engramCommand ] (
          builtins.readFile ../config/opencode/opencode.jsonc
        )
      )
    } "$out/opencode.jsonc"
    cp ${../config/opencode/cli.json} "$out/cli.json"
  '';
  opencodeConfig = pkgs.writeShellApplication {
    name = "opencode-config";
    runtimeInputs = [
      pkgs.nix
      pkgs.diffutils
      pkgs.findutils
    ];
    text = ''
      if [[ ''${1:-} != diff || $# != 2 || ! "$2" =~ ^(laptop|desktop)$ ]]; then
        echo "Usage: opencode-config diff laptop|desktop" >&2
        exit 2
      fi
      profile=$2
      repo="''${OPENCODE_CONFIG_REPO:-${config.home.homeDirectory}/Documents/repo/home}"
      reference=$(nix build --no-link --print-out-paths \
        "$repo#homeConfigurations.$profile.config.local.opencode.renderedConfig")
      managed=$(nix build --no-link --print-out-paths \
        "$repo#homeConfigurations.$profile.config.home-files")
      exec ${pkgs.bash}/bin/bash ${./opencode-config-diff.sh} "$reference" "$managed"
    '';
  };
in
{
  imports = [ ./opencode-skills.nix ];

  options.local.opencode.renderedConfig = lib.mkOption {
    type = lib.types.package;
    readOnly = true;
    default = renderedConfig;
    description = "Rendered OpenCode configuration used for activation and drift inspection.";
  };

  config = {
    sops.secrets = builtins.listToAttrs (map mkOpencodeSecret opencodeSecretNames);

    # Keep goal state outside disposable Git worktrees.
    home.sessionVariables.OPENCODE_GOAL_STATE_PATH =
      "${config.xdg.stateHome}/opencode-goal-plugin/state.json";

    home.packages = [
      opencode.packages.${pkgs.stdenv.hostPlatform.system}.default
      ocmonitor
      engram
      (pkgs.python3.withPackages (pythonPackages: [ pythonPackages.pyyaml ]))
      opencodeConfig
    ];

    home.activation.backupOpencodeConfig = lib.hm.dag.entryBefore [ "linkGeneration" ] ''
      configDir=${lib.escapeShellArg "${config.xdg.configHome}/opencode"}
      if [[ ! -v DRY_RUN && ! -e "$configDir/.writable-config-migrated" ]]; then
        mkdir -p "$configDir"
        for name in opencode.jsonc cli.json; do
          target="$configDir/$name"
          backup="$target.pre-writable-backup"
          if [[ ( -e "$target" || -L "$target" ) ]] && ! cmp -s -- ${lib.escapeShellArg renderedConfig}/"$name" "$target"; then
            echo "OpenCode: replacing local changes in $target" >&2
          fi
          if [[ ( -e "$target" || -L "$target" ) && ! -e "$backup" ]]; then
            cp -L -- "$target" "$backup"
            chmod 600 "$backup"
          fi
        done
      fi
    '';

    home.activation.installWritableOpencodeConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      configDir=${lib.escapeShellArg "${config.xdg.configHome}/opencode"}
      if [[ ! -v DRY_RUN ]]; then
        mkdir -p "$configDir"
        for name in opencode.jsonc cli.json; do
          target="$configDir/$name"
          source=${lib.escapeShellArg renderedConfig}/"$name"
          if [[ -e "$target" || -L "$target" ]] && ! cmp -s -- "$source" "$target"; then
            echo "OpenCode: replacing local changes in $target" >&2
          fi
          temp=$(mktemp "$configDir/.$name.XXXXXXXX")
          cp -- "$source" "$temp"
          chmod 644 "$temp"
          mv -fT -- "$temp" "$target"
        done
        touch "$configDir/.writable-config-migrated"
      fi
    '';

    xdg.configFile = {
      "ocmonitor/config.toml".source = ../config/ocmonitor/config.toml;

      "opencode/agents" = {
        source = ../config/opencode/agents;
        recursive = true;
      };
      "opencode/commands" = {
        source = ../config/opencode/commands;
        recursive = true;
      };
      "opencode/plugins" = {
        source = ../config/opencode/plugins;
        recursive = true;
      };
      "opencode/AGENTS.md".source = ../config/opencode/AGENTS.md;
      "opencode/plugins/engram.ts".text =
        builtins.replaceStrings [ ''?? "engram"'' ] [ ''?? "${engramCommand}"'' ]
          (
            assert pkgs.lib.hasInfix ''?? "engram"'' engramPluginSource;
            engramPluginSource
          );
    };
  };
}
