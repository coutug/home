# All fixture data is public and synthetic. The private identity remains in a
# test derivation, never in a production Home Manager generation.
{ pkgs }:
pkgs.runCommand "home-manager-synthetic-sops-fixture"
  {
    nativeBuildInputs = [
      pkgs.age
      pkgs.sops
    ];
  }
  ''
    set -eu
    mkdir -p "$out"
    age-keygen -o "$out/identity"
    chmod 0600 "$out/identity"
    recipient=$(age-keygen -y "$out/identity")
    printf 'synthetic: fixture\n' > kubeconfig.yaml
    printf 'synthetic fixture\n' > opencode.binary
    sops --encrypt --age "$recipient" --input-type yaml --output-type yaml kubeconfig.yaml > "$out/kubeconfig.yaml"
    sops --encrypt --age "$recipient" --input-type binary --output-type binary opencode.binary > "$out/opencode.binary"
  ''
