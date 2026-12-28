profile:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  manifest = ./. + "/${profile}.txt";
  settings = pkgs.writeText "pkg-audit-${profile}.json" (
    builtins.toJSON {
      inherit profile;
      expected = if builtins.pathExists manifest then builtins.readFile manifest else null;
      checkout = "${config.home.homeDirectory}/Documents/repo/home/home/packages/${profile}.txt";
      nix = map lib.getName config.home.packages;
      # Arch name -> additional Home Manager package names.
      aliases = {
        engram-bin = [ "engram" ];
      };
      # Arch name -> Nix name -> reason both installations are needed.
      exceptions = { };
    }
  );
  audit = pkgs.writeShellScriptBin "pkg-audit" ''
    exec ${lib.getExe pkgs.python3} ${./audit.py} ${settings}
  '';
in
{
  home.packages = [ audit ];
  home.activation.auditPackages = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    run ${audit}/bin/pkg-audit || echo "pkg-audit: continuing activation despite audit failure" >&2
  '';
}
