#!/usr/bin/env bash
set -euo pipefail

stop() { echo "Cleanup stopped: $*" >&2; exit 1; }
case "${1:-}" in
    preview) root=$(git rev-parse --show-toplevel); target=$(realpath -e -- "$root") ;;
    apply) [[ $# == 2 ]] || stop "expected apply WORKTREE"; target=$2 ;;
    *) stop "expected preview or apply WORKTREE" ;;
esac

trees=$(git worktree list --porcelain)
main=${trees%%$'\n'*}
main=${main#worktree }
[[ $main == /* && $target == /* && $target != / && $target != "$main" &&
   $target != *$'\n'* && $main != "$target/"* ]] || stop "unsafe worktree path"
[[ $(realpath -e -- "$target") == "$target" && -f $target/.git ]] || stop "invalid linked worktree"
grep -Fxq -- "worktree $target" <<< "$trees" || stop "not registered"
wt() { git -C "$target" "$@"; }
[[ $(wt rev-parse --show-toplevel) == "$target" ]] || stop "wrong worktree root"
identity=$(stat -c '%d:%i' -- "$target")
common=$(git rev-parse --path-format=absolute --git-common-dir)
[[ $(wt rev-parse --path-format=absolute --git-common-dir) == "$common" ]] || stop "different repository"
ref=$(wt symbolic-ref HEAD)
[[ $ref == refs/heads/* ]] || stop "not a local branch"
branch=${ref#refs/heads/}
commit=$(wt rev-parse --verify "$ref")
remote=$(wt config --get-all "branch.$branch.remote")
merge=$(wt config --get-all "branch.$branch.merge")
[[ -n $remote && $remote != . && $remote != -* && $remote != *$'\n'* &&
   $merge == refs/heads/* ]] || stop "invalid upstream"
git check-ref-format "$merge"
url=$(git remote get-url --push --all "$remote")
[[ $url != *$'\n'* && $url == "$(git remote get-url "$remote")" ]] || stop "ambiguous remote"

remote_state() {
    git ls-remote --symref -- "$remote" HEAD "$merge"
}
state=$(remote_state)
default=$(awk '$1=="ref:" && $3=="HEAD" {print $2}' <<< "$state")
[[ $default == refs/heads/* ]] || stop "unknown remote default"
for name in "$ref" "$merge"; do
    [[ $name != refs/heads/main && $name != refs/heads/master && $name != "$default" ]] ||
        stop "protected branch"
done
awk -F '\t' -v ref="$merge" '$2==ref {found=1} END {exit !found}' <<< "$state" ||
    stop "missing remote branch"
status=$(wt status --porcelain --untracked-files=all --ignore-submodules=none)
[[ -z $status ]] || stop "dirty worktree"
if [[ $1 == preview ]]; then
    ignored=$(wt ls-files --others --ignored --exclude-standard)
    printf 'Main: %s\nWorktree: %s\nLocal: %s\nRemote: %s\nRemote branch: %s\nIgnored:\n%s\n' \
        "$main" "$target" "$branch" "$remote" "${merge#refs/heads/}" "$ignored"
    exit 0
fi

[[ $(pwd -P) == "$main" ]] || stop "run apply from the main worktree root"
git worktree remove -- "$target"
echo "Removed Git worktree"
if [[ -e $target || -L $target ]]; then
    trees=$(git worktree list --porcelain)
    [[ $trees != *"worktree $target"* && ! -L $target && ! -e $target/.git &&
       $(realpath -e -- "$target") == "$target" &&
       $(stat -c '%d:%i' -- "$target") == "$identity" ]] || stop "unsafe residual directory"
    rm -rf --one-file-system -- "$target"
fi
echo "Removed worktree directory"
[[ $(git rev-parse --verify "$ref") == "$commit" ]] || stop "local branch changed"
git branch -d -- "$branch"
echo "Removed local branch"
[[ $(git remote get-url --push --all "$remote") == "$url" &&
   $(remote_state) == "$state" ]] || stop "remote changed"
git push --delete -- "$remote" "$merge"
echo "Removed remote branch"
