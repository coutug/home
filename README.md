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

### Workstation package audit

Prefer Home Manager for user configuration, even when Pacman or Yay installs
the program. Keep intentional explicit Arch packages in `home/packages/<profile>.txt`
(one name per line, sorted). The laptop list is an initial snapshot for review.
Desktop skips comparison until you review `pacman -Qqe | LC_ALL=C sort` **on the
desktop** and add `home/packages/desktop.txt` to Git. Do not overwrite a reviewed
manifest with a fresh snapshot: that would hide drift.

Each workstation activation runs `pkg-audit` against the new generation. Run it
manually to check the active generation, not unactivated edits. It reads
`/usr/bin/pacman -Qqe` (including Yay installs), never changes packages and
does not block activation, even if Pacman fails. It checks explicit names,
not versions, dependency-only installs, or other package managers.

- **Missing**: restore the explicit install or remove the obsolete requirement.
- **Undeclared**: in an interactive terminal, `pkg-audit` (including during
  activation) offers one `(y/N)` prompt to add all listed names to the manifest
  in `~/Documents/repo/home`. Only `y` or `Y` accepts. Decline to add a subset
  manually. Missing names stay in the file. No commit is made. Review the diff;
  the next switch picks up the edit. A missing, symlinked or diverging checkout
  manifest is not updated. Non-interactive runs only report differences.
- **Possible duplicates**: choose one installer. The audit compares explicit Arch
  names with `lib.getName` for `home.packages`, not executable names. In
  `home/packages/default.nix`, add alternate names to `aliases`, for example
  `engram-bin = [ "engram" ];`. Exact matches still count. If both installs
  are necessary, record a specific reason under `exceptions`, for example
  `git.git = "System tooling requires /usr/bin/git; user shell uses Nix Git.";`.
  Exceptions only suppress that pair, never manifest drift.

### Continuous integration

`.github/workflows/tests.yml` runs one `Tests` job on every repository branch
push, including Renovate branch pushes. Opening a PR does not trigger a
second run. The read-only job checks
the locked flake, Python and Node regressions, and K9s aliases. It does not
build production activation packages or run nspawn activation tests; those
remain opt-in locally. No production secrets or deployment are used. Do not
require the `Tests` check for merging until a complete GitHub-hosted branch
run succeeds.

### Renovate

Renovate runs Mondays at 01:00 UTC or via **Actions → Renovate → Run workflow**
on the default branch. Store `RENOVATE_TOKEN` as a repository Actions secret.
Use a fine-grained PAT limited to this repository, with Contents,
Pull requests and Workflows read/write (Metadata read is automatic).
Workflow access permits action updates. Unlike the built-in workflow token,
the PAT lets PR checks start automatically. Never expose it to `Tests`.
The branch guard applies only to this job. Other workflows on branches in
this repository can reference the secret, so restrict write access to trusted users.

The native Nix manager runs `nix flake update` as one lock maintenance PR.
It leaves channel references and explicit tags in `flake.nix` unchanged.
A separate Renovate rule tracks OpenCode releases tagged `vX.Y.Z` and runs
`nix flake update opencode` in the same PR as the tag change.
GitHub Actions minor, patch and digest updates share a separate PR;
major versions get individual PRs. Review and merge manually.

In `home/config/opencode/opencode.jsonc`, Renovate tracks exact npm versions
in `plugins` and `npx` commands, and `github:owner/repo#vX.Y.Z` plugin tags.
It groups non-breaking minor and patch updates. Majors and updates flagged
as breaking (including some `0.x` releases) stay separate. Review the JSONC
diff for version-only changes; OpenCode and `npx` still install at runtime.

Renovate tracks OCMonitor through the PyPI source filename in `flake.nix`.
After changing the filename, run `nix flake update ocmonitor` and verify
only that input changed. Both workstation tests run `ocmonitor --help`.

Renovate looks up both k0s charts in the repositories declared in
`hosts/k0s/k0s-config.nix`. Each chart gets its own PR, separate from
application updates and major upgrades. Cilium stays on `-pre.N` releases.
Switching to RC or stable requires a deliberate policy change. Use
`--dry-run=lookup` instead of `extract` below to check both registries.
Review the generated spec with `nix eval --json --file hosts/k0s/k0s-config.nix extensions.helm`:
only chart versions should change. No deployment is needed.

Validate with `renovate-config-validator --strict` and inspect discovery with
`LOG_LEVEL=debug RENOVATE_CONFIG="$(cat renovate.json)" renovate --platform=local --dry-run=extract`.
After merging, dispatch twice with an update pending. Verify the same bot
PR remains open and its branch push passes `Tests` with lock changes forbidden.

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

Renovate updates the Linux x86_64 archive and OpenCode plugin in one PR.
To reproduce, change both tags and the archive filename in `flake.nix` to
the same stable release, then run:

```sh
nix flake update engram-bin engram-plugin
nix flake check --no-update-lock-file
nix build --no-link .#homeConfigurations.laptop.activationPackage .#homeConfigurations.desktop.activationPackage
```

Review both locked URLs and hashes. Flake checks build the binary and reject
mismatched tags and incomplete plugin exports. If upstream changes the final
export, review the plugin integration before adjusting the check.
After an approved Home Manager activation,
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
