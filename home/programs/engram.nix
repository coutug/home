{ pkgs, binaryUrl, pluginUrl, archive, plugin }:
let
  tag = baseNameOf (dirOf binaryUrl);
  version = pkgs.lib.removePrefix "v" tag;
  pluginSource = builtins.readFile plugin;
in
assert builtins.match "v[0-9]+\\.[0-9]+\\.[0-9]+" tag != null;
assert baseNameOf binaryUrl == "engram_${version}_linux_amd64.tar.gz";
assert pkgs.lib.hasSuffix "/${tag}/plugin/opencode/engram.ts" pluginUrl;
assert pkgs.lib.hasInfix ''?? "engram"'' pluginSource;
assert pkgs.lib.hasSuffix ''export default { id: "engram", server: Engram, setup: setupEngramV2 }'' (pkgs.lib.removeSuffix "\n" pluginSource);
{
  inherit pluginSource;
  package = pkgs.stdenvNoCC.mkDerivation {
    pname = "engram";
    inherit version;
    src = archive.outPath;
    unpackPhase = ''
      gzip -t "$src"
      tar -xzf "$src" engram
    '';
    installPhase = ''
      install -Dm755 engram "$out/bin/engram"
    '';
    meta.platforms = [ "x86_64-linux" ];
  };
}
