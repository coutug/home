"""Inspect activated Home Manager guest. Invoked inside systemd-nspawn only."""

import json
import os
from pathlib import Path
import stat
import subprocess
import sys


profile, expected_file, activation_package = sys.argv[1:]
expected = json.loads(Path(expected_file).read_text())
home = Path("/home/gabriel")


def check(condition, stage, detail):
    if not condition:
        raise AssertionError(f"{profile}: {stage}: {detail}")


def run(command):
    result = subprocess.run(command, capture_output=True, text=True)
    check(result.returncode == 0, "command", f"{command!r}: {result.stderr.strip()}")
    return result.stdout.strip()


check(os.getuid() == 1000, "identity", "expected user gabriel (uid 1000)")
check(home.is_dir(), "home", f"{home} missing")
check(profile in ("laptop", "desktop"), "profile", f"unexpected {profile}")

# Inventory covers recursively generated home files, not only hand-picked examples.
check(expected["inventory"], "inventory", "no managed files")
source_root = Path(expected["homeFiles"])
check(source_root.is_dir(), "generated inventory", str(source_root))


def has_managed_link(path):
    return any(candidate.is_symlink() for candidate in (path, *path.parents) if candidate != home and home in candidate.parents)


managed = 0
for entry in expected["inventory"]:
    path = home / entry["target"]
    managed += 1
    if entry["recursive"]:
        check(path.is_dir(), "inventory", f"{path}: missing managed directory")
        # A parent may itself be a managed directory symlink.
        for child in path.rglob("*"):
            if child.is_symlink():
                check(child.exists(), "inventory", f"{child}: dangling managed link")
                managed += 1
    else:
        check(has_managed_link(path), "inventory", f"{path}: missing managed link")
        check(path.exists(), "inventory", f"{path}: dangling managed link")
        check(path.resolve() == (source_root / entry["target"]).resolve(), "inventory", f"{path}: wrong target")
for directory, _, filenames in os.walk(source_root, followlinks=True):
    for filename in filenames:
        source = Path(directory) / filename
        relative = source.relative_to(source_root)
        path = home / relative
        check(path.exists(), "generated inventory", f"{path}: missing or dangling")
        check(has_managed_link(path), "generated inventory", f"{path}: not managed by link")
        check(path.resolve() == source.resolve(), "generated inventory", f"{path}: wrong target")
        managed += 1

for relative in (
    ".config/k9s/aliases.yaml",
    ".kube/kubie.yaml",
    ".ssh/config",
    ".config/ocmonitor/config.toml",
    ".config/opencode/AGENTS.md",
    ".config/opencode/commands/implement-issues.md",
    ".config/opencode/skills/implement/SKILL.md",
    ".config/opencode/skills/frontend-design/SKILL.md",
    ".config/opencode/skills/web-design-guidelines/SKILL.md",
    ".config/opencode/skills/supabase-postgres-best-practices/SKILL.md",
):
    path = home / relative
    check(path.is_symlink() and path.is_file(), "representative file", str(path))
hypr_config = home / ".config/hypr/config"
check(
    (hypr_config.is_symlink() and hypr_config.is_dir())
    if profile == "laptop"
    else not hypr_config.exists() and not hypr_config.is_symlink(),
    "profile isolation",
    str(hypr_config),
)

for relative in (".config/opencode/opencode.jsonc", ".config/opencode/cli.json"):
    path = home / relative
    check(path.is_file() and not path.is_symlink(), "writable OpenCode file", str(path))
    check(os.access(path, os.W_OK), "writable OpenCode file", f"{path}: not writable")

hypr = ("hyprland.lua", "hypridle.conf", "hyprlock.conf")
for name in hypr:
    path = home / ".config/hypr" / name
    check(
        path.is_symlink() and path.is_file() if profile == "laptop" else not path.exists() and not path.is_symlink(),
        "profile isolation",
        str(path),
    )
quadlet = home / ".config/containers/systemd/vllm.container"
check(
    quadlet.is_symlink() and quadlet.is_file()
    if profile == "desktop"
    else not quadlet.exists() and not quadlet.is_symlink(),
    "profile isolation",
    str(quadlet),
)

profile_link = home / ".local/state/home-manager/gcroots/current-home"
check(profile_link.is_symlink(), "active generation", str(profile_link))
generation = profile_link.resolve()
check(generation.is_dir(), "active generation", str(profile_link))
check(generation == Path(activation_package), "active generation", f"{generation} != {activation_package}")
check((generation / "home-path").resolve() == Path(expected["homePath"]), "active generation", str(generation))
home_path = Path(expected["homePath"])
profile_path = Path(expected["profileDirectory"])
check(profile_path.exists(), "package profile", str(profile_path))
check((profile_path / "bin").is_dir(), "package profile", str(profile_path))
check(home_path.is_dir(), "package environment", str(home_path))
for command in ("k9s", "kubectl", "ocmonitor", "pkg-audit"):
    check((profile_path / "bin" / command).is_file(), "package", f"{command} missing from profile")
    script = f'. "{profile_path}/etc/profile.d/hm-session-vars.sh"; command -v {command}'
    resolved = run(["bash", "-c", script])
    check(
        Path(resolved).is_file() and Path(resolved).samefile(profile_path / "bin" / command),
        "user shell",
        f"{command} resolved to {resolved!r}",
    )

run([str(profile_path / "bin" / "ocmonitor"), "--help"])

check(expected["secretPaths"], "secrets", "no configured secrets")
check(
    set(expected["secretNames"])
    == {
        "kubeconfig/nixos-mini.yml",
        "opencode/gh-token",
        "opencode/google-drive-client-id",
        "opencode/google-drive-client-secret",
        "opencode/penpot-url",
        "opencode/vllm-url",
    },
    "secrets",
    f"unexpected secret names: {expected['secretNames']}",
)
check(expected["testSecretPaths"] == expected["secretPaths"], "secrets", "test destinations differ")
check(expected["testSecretModes"] == expected["secretModes"], "secrets", "test modes differ")
check(expected["testSecretFormats"] == expected["secretFormats"], "secrets", "test formats differ")
check(expected["testSecretKeys"] == expected["secretKeys"], "secrets", "test keys differ")
check(all(mode == "0600" for mode in expected["secretModes"]), "secrets", "unexpected secret mode")
expected_secrets = [
    home / ".kube/kubeconfig/nixos-mini.yml",
    *(
        home / ".config/opencode" / name
        for name in (
            "gh-token",
            "google-drive-client-id",
            "google-drive-client-secret",
            "penpot-url",
            "vllm-url",
        )
    ),
]
check(
    set(expected["secretPaths"]) == {str(path) for path in expected_secrets},
    "secrets",
    f"unexpected secret destinations: {expected['secretPaths']}",
)
directory = home / ".kube/kubeconfig"
check(
    directory.is_dir() and stat.S_IMODE(directory.stat().st_mode) == 0o700,
    "kubeconfig permissions",
    str(directory),
)
for target in expected["secretPaths"]:
    path = Path(target)
    check(path.is_symlink() and path.is_file(), "secret link", str(path))
    resolved = path.resolve()
    info = resolved.stat()
    check(info.st_uid == os.getuid(), "secret owner", f"{path} -> {resolved}")
    check(stat.S_IMODE(info.st_mode) == 0o600, "secret mode", f"{path} -> {resolved}")
print(f"{profile}: {managed} managed checks; packages, boundaries and secret metadata OK")
