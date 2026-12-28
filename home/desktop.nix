{ ... }:
{
  imports = [
    ./common.nix
    (import ./packages "desktop")
    ./programs/vllm.nix
    ./programs/wireplumber.nix
  ];
}
