{
  pkgs,
  profile,
}:
pkgs.runCommand "home-manager-${profile}-syntax"
  {
    nativeBuildInputs = [
      pkgs.nix
      pkgs.findutils
    ];
    src = ../.;
  }
  ''
    set -e
    export NIX_STATE_DIR="$TMPDIR/nix-state"
    export NIX_LOG_DIR="$TMPDIR/nix-log"
    export NIX_CONF_DIR="$TMPDIR/nix-conf"
    mkdir -p "$NIX_STATE_DIR" "$NIX_LOG_DIR" "$NIX_CONF_DIR"
    while IFS= read -r -d "" file; do
      echo "${profile}: syntax: ''${file#"$src"/}"
      nix-instantiate --parse "$file" >/dev/null || {
        echo "${profile}: syntax failed: ''${file#"$src"/}" >&2
        exit 1
      }
    done < <(
      find "$src/home" -type f -name '*.nix' \
        ! -name server.nix \
        ! -name vllm.nix \
        ! -name hypr.nix -print0
      printf '%s\0' "$src/home/${
        if profile == "laptop" then "programs/hypr.nix" else "programs/vllm.nix"
      }"
    )
    for file in "$src/flake.nix" "$src/tests/profile-"*.nix "$src/tests/nspawn-smoke.nix" "$src/tests/sops-fixture.nix"; do
      echo "${profile}: syntax: ''${file#"$src"/}"
      nix-instantiate --parse "$file" >/dev/null || {
        echo "${profile}: syntax failed: ''${file#"$src"/}" >&2
        exit 1
      }
    done
    touch "$out"
  ''
