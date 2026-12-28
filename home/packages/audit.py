"""Compare explicit host packages with the activated workstation profile."""

import json
from pathlib import Path
import subprocess
import sys
from tempfile import TemporaryDirectory


def report(settings, installed):
    expected = set(settings["expected"].splitlines())
    missing = sorted(expected - installed)
    undeclared = sorted(installed - expected)
    nix = set(settings["nix"])
    duplicates = []
    for arch in sorted(installed):
        names = {arch, *settings["aliases"].get(arch, [])}
        for name in sorted(names & nix):
            if not settings["exceptions"].get(arch, {}).get(name, "").strip():
                duplicates.append((arch, name))

    for label, items in [
        ("Expected", expected), ("Installed", installed), ("Missing", missing),
        ("Undeclared", undeclared), ("Duplicates", duplicates),
    ]:
        print(f"  {label:<12} {len(items):>5}")
    for title, items in [("Missing explicit packages", missing), ("Undeclared explicit packages", undeclared)]:
        if items:
            print(f"\n{title}:")
            for name in items:
                print(f"  - {name}")
    if duplicates:
        width = max(4, max(len(arch) for arch, _ in duplicates))
        print("\nPossible duplicates:")
        print(f"  {'Arch':<{width}}  Home Manager")
        for arch, name in duplicates:
            print(f"  {arch:<{width}}  {name}")
    total = len(missing) + len(undeclared) + len(duplicates)
    print(f"\nDifferences to review: {total}")
    return undeclared


def offer_additions(settings, undeclared):
    path = Path(settings["checkout"])
    baseline = settings["expected"]
    if path.is_symlink() or not path.is_file() or path.read_text() != baseline:
        print(f"Skipped update: {path} is unavailable or differs from this generation.")
        return
    try:
        answer = input(f"Add all undeclared packages ({len(undeclared)}) to {path}? (y/N) ")
    except (EOFError, KeyboardInterrupt):
        print()
        return
    if answer.strip().lower() != "y":
        return

    # Stage next to the manifest so replacement cannot leave a partial file.
    with TemporaryDirectory(dir=path.parent) as directory:
        updated = Path(directory) / path.name
        updated.write_text("\n".join(sorted(baseline.splitlines() + undeclared)) + "\n")
        if path.is_symlink() or path.read_text() != baseline:
            print("Skipped update: manifest changed during confirmation.")
            return
        updated.replace(path)
    print("Manifest updated. Review the Git diff. Changes apply on the next switch.")


def main(settings):
    print(f"pkg-audit ({settings['profile']}):", flush=True)
    if settings["expected"] is None:
        print("Skipped: no package manifest for this profile.")
        return 0
    try:
        output = subprocess.check_output(["/usr/bin/pacman", "-Qqe"], text=True)
    except (OSError, subprocess.CalledProcessError) as error:
        print(f"Cannot read explicit packages: {error}", file=sys.stderr)
        return 1
    undeclared = report(settings, set(output.splitlines()))
    if undeclared and sys.stdin.isatty() and sys.stdout.isatty():
        try:
            offer_additions(settings, undeclared)
        except OSError as error:
            print(f"Cannot update manifest: {error}", file=sys.stderr)
            return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(json.loads(Path(sys.argv[1]).read_text())))
