{ ... }:
{
  imports = [
    ./common.nix
    (import ./packages "laptop")
    ./programs/hypr.nix
    ./programs/wireplumber.nix
  ];
}
