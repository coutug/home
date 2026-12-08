#!/usr/bin/env bash
set -uo pipefail

if (( $# != 2 )); then
  echo "Usage: opencode-config diff <reference-directory> <managed-paths-file>" >&2
  exit 2
fi

reference=$1
managed=$2
local_config="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"
status=0

for name in opencode.jsonc cli.json; do
  if ! diff -u --label "repository/$name" --label "local/$name" \
    "$reference/$name" "$local_config/$name"; then
    status=1
  fi
done

for directory in plugins skills; do
  if [[ -d "$local_config/$directory" ]]; then
    while IFS= read -r -d '' path; do
      relative=${path#"$local_config/"}
      if [[ ! -e "$managed/.config/opencode/$relative" && ! -L "$managed/.config/opencode/$relative" ]]; then
        printf 'Local addition: %s\n' "$relative"
        status=1
      fi
    done < <(find "$local_config/$directory" \( -type f -o -type l \) -print0)
  fi
done

exit "$status"
