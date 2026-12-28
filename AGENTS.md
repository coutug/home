# AGENT – Nix configurations

This repo manages Home Manager profiles, NixOS host configurations, and SOPS-encrypted secrets through the root `flake.nix`.

## Baseline
- `nixpkgs`: `nixos-26.05`
- `home-manager`: `release-26.05`
- `nixgl`, `sops-nix`, and `opencode` are pinned in `flake.lock`
- target system: `x86_64-linux`
- `allowUnfree = true`

## Repository map
- `home/`: Home Manager profiles and reusable program modules
- `hosts/`: NixOS host configurations
- `secrets/`: SOPS-encrypted data consumed by the configs. Never manipulate any of those values
- `modules/`: shared NixOS modules
- `tests/`: focused regressions and opt-in standalone workstation activation tests

## Global rules
- Keep all changes declarative and reproducible through the flake.
- For workstation package ownership, manifests, aliases and justified duplicates,
  follow README.md → Workstation package audit. Only add undeclared names
  after interactive confirmation. Never change installed packages during audit.
- Do not run deployment commands (`home-manager switch`, `nixos-rebuild`, `nixos-anywhere`) without explicit approval.
- Never commit plaintext secrets; use SOPS.
- Run `nix flake check` before push or deployment.
- CI runs on repository pushes only, not pull-request events; the single
  `Tests` job covers flake validation and focused regressions, not activation.
- Run `nix build -L --no-link .#test-laptop` or `.#test-desktop` for independent
  standalone activation coverage; these nspawn tests require daemon
  `uid-range`, `auto-allocate-uids`, and `cgroups` support (see `README.md`).
- Keep activation tests in `tests/` aligned with profile changes: update explicit
  paths, package checks, and synthetic secret fixtures/assertions when their
  contracts change; run the affected `test-laptop` or `test-desktop` target.
- If structure or operational rules change, update the relevant `AGENTS.md`.
