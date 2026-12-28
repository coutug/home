{
  pkgs,
  profile,
  real,
  testProfile,
  fixture,
  smoke,
}:
let
  lib = pkgs.lib;
  secrets = real.config.sops.secrets;
  secretPaths = map (secret: secret.path) (builtins.attrValues secrets);
  testSecrets = testProfile.config.sops.secrets;
  secretNames = builtins.attrNames secrets;
  activationClosure = pkgs.closureInfo { rootPaths = [ testProfile.activationPackage ]; };
  inventory = lib.mapAttrsToList (_: file: {
    inherit (file) target recursive;
  }) (lib.filterAttrs (_: file: file.enable) testProfile.config.home.file);
  # Keep all expected paths and metadata derived from the unmodified configuration.
  expected = pkgs.writeText "home-manager-${profile}-expected.json" (
    builtins.toJSON {
      inherit
        secretPaths
        inventory
        secretNames
        ;
      testSecretPaths = map (secret: secret.path) (builtins.attrValues testSecrets);
      testSecretModes = map (secret: secret.mode) (builtins.attrValues testSecrets);
      secretModes = map (secret: secret.mode) (builtins.attrValues secrets);
      secretFormats = map (secret: secret.format) (builtins.attrValues secrets);
      testSecretFormats = map (secret: secret.format) (builtins.attrValues testSecrets);
      secretKeys = map (secret: secret.key) (builtins.attrValues secrets);
      testSecretKeys = map (secret: secret.key) (builtins.attrValues testSecrets);
      homeFiles = toString testProfile.config.home-files;
      homePath = toString testProfile.config.home.path;
      profileDirectory = testProfile.config.home.profileDirectory;
    }
  );
  # The test-only identity is absent from the production profile closure.
  # It is copied from a synthetic fixture into this ephemeral guest.
  guestCheck = pkgs.writeText "check-home-manager-${profile}.py" (
    builtins.readFile ./profile-activation-check.py
  );
  check = pkgs.writeShellApplication {
    name = "check-home-manager-${profile}";
    runtimeInputs = [ pkgs.python3 ];
    text = ''
      exec python3 ${guestCheck} ${lib.escapeShellArg profile} ${expected} ${testProfile.activationPackage}
    '';
  };
in
pkgs.testers.runNixOSTest {
  name = "home-manager-${profile}-activation";
  containers.machine =
    { pkgs, config, ... }:
    let
      closure = pkgs.closureInfo {
        rootPaths = [
          config.system.build.toplevel
          testProfile.activationPackage
          activationClosure
        ];
      };
      runNspawn = pkgs.callPackage (
        pkgs.path + "/nixos/modules/virtualisation/nspawn-container/run-nspawn"
      ) { };
      options = builtins.filter (
        option: option != "--bind-ro=/nix/store:/nix/store"
      ) config.virtualisation.systemd-nspawn.options;
      arguments = lib.cli.toCommandLineShellGNU { } {
        container-name = config.system.name;
        root-dir = config.virtualisation.rootDir;
        interfaces-json = builtins.toJSON (builtins.attrValues config.virtualisation.allInterfaces);
        init = "${config.system.build.toplevel}/init";
        cmdline-json = builtins.toJSON config.virtualisation.cmdline;
      };
      prepare = pkgs.writeShellScript "prepare-${profile}-private-store" ''
        set -euo pipefail
        export PATH=${
          lib.makeBinPath [
            pkgs.coreutils
            pkgs.util-linux
            pkgs.gnugrep
          ]
        }
        trap 'echo "${profile}: runner: private store preparation failed at line $LINENO" >&2' ERR
        mount --make-rprivate /
        store=$(mktemp -d "$PWD/${profile}-store.XXXXXXXX")
        chmod 0755 "$store"
        while IFS= read -r source; do
          target="$store/''${source##*/}"
          echo "${profile}: runner: prepare $source" >&2
          if test -L "$source"; then
            ln -s "$(readlink "$source")" "$target"
            test "$(readlink "$source")" = "$(readlink "$target")"
          else
            if test -d "$source"; then
              mkdir "$target"
            elif test -f "$source"; then
              touch "$target"
            else
              echo "${profile}: runner: unsupported store path $source" >&2
              exit 1
            fi
            mount --bind "$source" "$target"
            mount -o remount,bind,ro "$target"
            findmnt -n -o VFS-OPTIONS --mountpoint "$target" | grep -qw ro
          fi
        done < ${closure}/store-paths
        exec ${lib.getExe runNspawn} ${arguments} ${lib.escapeShellArgs options} \
          "--bind=$store:/nix/store" "$@"
      '';
    in
    {
      system.build.nspawn = lib.mkForce (
        pkgs.writeShellScriptBin "run-machine-nspawn" ''
          exec ${pkgs.util-linux}/bin/unshare --mount ${prepare} "$@"
        ''
      );
      security.pam.services.systemd-user.text = ''
        auth sufficient ${pkgs.linux-pam}/lib/security/pam_permit.so
        account sufficient ${pkgs.linux-pam}/lib/security/pam_permit.so
        password sufficient ${pkgs.linux-pam}/lib/security/pam_permit.so
        session sufficient ${pkgs.linux-pam}/lib/security/pam_permit.so
      '';
      systemd.services."user@" = {
        serviceConfig.Environment = "XDG_RUNTIME_DIR=/run/user/%i";
      };
      users.users.gabriel = {
        isNormalUser = true;
        uid = 1000;
        home = "/home/gabriel";
        linger = true;
      };
      environment.systemPackages = [
        pkgs.nix
        pkgs.jq
        pkgs.systemd
        check
      ];
      nix.settings.experimental-features = [ "nix-command" ];
    };
  testScript = ''
    import os

    # Store reference makes the runner smoke test a prerequisite, not a sibling.
    assert os.path.exists("${smoke}"), "${profile}: runner smoke result missing"
    machine.start()
    machine.wait_for_unit("multi-user.target")
    machine.wait_for_unit("user@1000.service")
    machine.succeed("test -S /run/user/1000/bus")
    machine.succeed("runuser -u gabriel -- env XDG_RUNTIME_DIR=/run/user/1000 systemctl --user is-active default.target")
    with subtest("${profile}: private Nix store"):
        machine.succeed("NIX_REMOTE=local nix-store --load-db < ${activationClosure}/registration")
        machine.succeed("runuser -u gabriel -- nix-store --query --requisites ${testProfile.activationPackage} >/dev/null")
        machine.succeed("runuser -u gabriel -- nix-build --quiet --expr '{}' --no-out-link")
        machine.succeed("runuser -u gabriel -- nix-store --add /etc/hostname")
    with subtest("${profile}: synthetic identity"):
        machine.succeed("install -d -m 0700 -o gabriel -g users /home/gabriel/.config /home/gabriel/.config/sops /home/gabriel/.config/sops/age")
        machine.succeed("install -m 0600 -o gabriel -g users ${fixture}/identity /home/gabriel/.config/sops/age/keys.txt")
    with subtest("${profile}: clean standalone home"):
        machine.succeed("test ! -e /home/gabriel/.config/k9s/aliases.yaml && test ! -e /home/gabriel/.local/state/home-manager/gcroots/current-home")
    with subtest("${profile}: standalone activation"):
        status, output = machine.execute("runuser -u gabriel -- env HOME=/home/gabriel USER=gabriel XDG_RUNTIME_DIR=/run/user/1000 VERBOSE=1 ${testProfile.activationPackage}/activate")
        print(output)
        if status:
            raise AssertionError("${profile}: activation returned " + str(status))
        assert "pkg-audit (${profile}):" in output, "workstation audit did not run"
    with subtest("${profile}: SOPS user service"):
        machine.wait_until_succeeds("runuser -u gabriel -- env XDG_RUNTIME_DIR=/run/user/1000 systemctl --user show -p Result sops-nix.service | grep -qx 'Result=success' && test -L /home/gabriel/.kube/kubeconfig/nixos-mini.yml", timeout=90)
    with subtest("${profile}: installed files and package environment"):
        machine.succeed("runuser -u gabriel -- env HOME=/home/gabriel USER=gabriel XDG_RUNTIME_DIR=/run/user/1000 check-home-manager-${profile}", timeout=180)
  '';
}
