# Nix home & host configurations

Declarative Home Manager profiles, NixOS host definitions, and SOPS-encrypted secrets live in this repo and are wired through the root `flake.nix`.

## Layout
- `home/`: Home Manager configuration for `gabriel` (`common.nix`, `laptop.nix`, `desktop.nix`, `server.nix`, `programs/`, `config/`, `dotfiles/`)
- `hosts/`: NixOS hosts (`nixos-mini1`, `nixos-mini2`, `nixos-mini3`)
- `secrets/`: encrypted data consumed by the configs
- `modules/`: shared NixOS modules
- `result/`: build output; ignore it

## Workflows
- Refresh/verify inputs with `nix flake update`, `nix flake show`, and `nix flake check`
- Ask before running any `home-manager switch`, `nixos-rebuild`, or `nixos-anywhere` command
- Hosts use `disk-config.nix`; bootstrap generates `hardware-configuration.nix` with `nixos-generate-config`

### Continuous integration

`.github/workflows/tests.yml` runs one `Tests` job on every repository branch
push, including `main`; pull requests alone do not start a run. The job checks
the locked flake, Python and Node regressions, and K9s aliases. It does not
build production activation packages or run nspawn activation tests; those
remain opt-in locally. No production secrets or deployment are used.

GitHub protects `main` with the `Tests` check required and strict up-to-date
branches. Push each proposed branch to this repository (not a fork) to produce
the check on its latest commit; a pull-request event alone does not start CI.
Missing or failing `Tests`, or a branch behind `main`, blocks merging. The
rule also applies to administrators; force pushes and branch deletion are
disabled. The check requirement was enabled after a successful GitHub-hosted
run on both the feature branch and `main`.

### Standalone workstation activation tests

Run either profile independently; these opt-in tests are not part of `nix flake check`:

```sh
nix build -L --no-link .#test-laptop
nix build -L --no-link .#test-desktop
```

Each target parses relevant Nix files, builds the unchanged standalone Home
Manager activation package against locked inputs, then tests activation as
`gabriel` in a fresh systemd-nspawn guest (no host home mounted). It checks
installed links and regular files, package commands, profile isolation, and
SOPS-managed path and permission metadata. Secrets use synthetic encrypted
fixtures and a test-only Age identity; production credentials are not used.
No `home-manager switch` or host deployment occurs.

The Nix daemon running the test must support `uid-range`, set
`auto-allocate-uids = true`, and enable the `auto-allocate-uids` and `cgroups`
experimental features with `use-cgroups = true`. A minimal nspawn guest and
systemd user session run first: failure there is a runner problem, not a
profile regression. Guest-only PAM and `XDG_RUNTIME_DIR` overrides allow the
user session to start in the Nix sandbox; workstation PAM is unchanged. Syntax
and production builds can still be checked separately with
`nix-instantiate --parse` and:

```sh
nix build --no-link .#homeConfigurations.laptop.activationPackage .#homeConfigurations.desktop.activationPackage
```

The activation guest needs a writable Nix store root and its own Nix database.
Before boot, its launcher creates a private store directory in the build
sandbox, preserves store symlinks, and bind-mounts existing closure entries
read-only beneath it. New store objects and all database/profile changes remain
private to the test. No host daemon socket or database is mounted. The launcher
requires the outer Nix build sandbox; do not run it directly with host root
privileges. Its diagnostics use stderr because the nspawn driver does not drain
launcher stdout.

### OpenCode configuration

After activating Home Manager, `opencode.jsonc` and `cli.json` are writable
regular files. Before switching again, run `opencode-config diff laptop` (or
`desktop`) from any directory to compare them with the current checkout's
rendered configuration. This also lists unmanaged files added under `plugins/`
and `skills/`. Set `OPENCODE_CONFIG_REPO` if the checkout is not at
`~/Documents/repo/home`. Exit status 1 means differences were found.

Import wanted changes manually into the repo before switching. Every activation
warns about differing JSON files and replaces both with the rendered repo
versions; unmanaged plugin and skill additions remain untouched. The first
activation saves existing JSON files as `*.pre-writable-backup` once. Do not
copy the rendered Engram binary path back into the repo: retain
`@ENGRAM_COMMAND@` there. When promoting an unmanaged plugin or skill to a
Nix-managed file, move its local copy aside before the first activation that
installs the managed link. `home-manager switch` requires separate approval.

### Update Engram

Home Manager pins the Linux x86_64 release binary and the OpenCode plugin to the
same Engram version in `home/programs/engram-version.json`. To update both hashes
and the version together, run:

```sh
python3 scripts/update-engram.py 3.7.2  # replace with the desired stable release
python3 tests/test_engram_update.py
nix flake check
nix build --no-link .#homeConfigurations.laptop.activationPackage .#homeConfigurations.desktop.activationPackage
```

Review the upstream release and generated diff before deploying. The script
downloads the release archive and plugin source to calculate their Nix hashes; it does not verify
signatures or activate anything. After an approved Home Manager activation,
restart any existing Engram HTTP server through its owner and compare
`engram version` with the version in `curl -fsS http://127.0.0.1:7437/health`.
Verify the actual executable selected by `command -v engram`; an older yay
installation may still take precedence in your shell. The MCP and plugin use
the Nix binary directly, unless `ENGRAM_BIN` overrides the plugin's default.
Remove stale overrides and revalidate OpenCode in a new session. Back up the
Engram data before upgrades, especially major releases.

## AGENTS guide
Read the nearest `AGENTS.md` before editing a subtree:
- `AGENTS.md`: repo-wide rules and baseline
- `home/AGENTS.md`: Home Manager conventions
- `hosts/nixos-mini1/AGENTS.md`: worker host specifics
- `hosts/nixos-mini2/AGENTS.md`: primary host specifics
- `hosts/nixos-mini3/AGENTS.md`: worker host specifics
- `secrets/AGENTS.md`: secret handling rules

## Notes
- Keep changes declarative and reproducible.
- Any new operational rule, module, workflow, or secret policy should be reflected in the relevant `AGENTS.md`.
- Profiles do not configure or install tmux/kmux, tmuxp/tmuxinator, VS Code, or VSCodium.
  This does not uninstall manually installed tools or remove unmanaged dotfiles.
- Run `python3 tests/test_cleanup.py` for removal and profile-composition regressions;
  use standalone activation tests above for clean workstation installs.
