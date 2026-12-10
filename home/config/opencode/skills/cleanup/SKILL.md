---
name: cleanup
description: Remove the current Git linked worktree and its local and tracked remote branches after explicit confirmation. Use when asked to clean up or delete the current worktree and branch.
metadata:
  opencode/autoinvoke: false
---

# Clean up current worktree

This task deletes local files and may delete a remote branch. Never infer consent from loading this skill. Run only in an agent permitted to perform the operation, such as `build`.

1. Inspect the current directory with Git. If you are not in the concern wortree folder, move to it before continuing. Resolve the current worktree's canonical path and the main worktree's path using `git worktree list --porcelain`. If the current directory is outside a linked worktree, stop and explain. Do not remove the main worktree. Require an attached local branch; stop on detached HEAD.
2. Identify the branch's configured upstream, if any, including its remote name and remote branch name. Do not guess `origin` or a branch with the same name. Stop if the upstream is missing or ambiguous when remote deletion is requested. Determine the remote's default branch from an authoritative reference; if it cannot be determined, stop. Refuse to delete `main`, `master`, or the remote default branch, locally or remotely.
3. Check that the worktree has no modified, staged, or untracked files. Ignored files may remain; list them for confirmation. If any check cannot be established, stop rather than force deletion or discard files.
4. Show the user the exact canonical worktree path, local branch, remote and remote branch, and ignored files. Warn that removing the worktree permanently deletes its local files, including ignored files, and deleting the remote branch affects collaborators. Ask for explicit confirmation of these exact targets and wait for the reply. Do not treat an earlier request as confirmation.
5. Recheck the worktree, branch, upstream, default branch, and cleanliness after confirmation. If any target or safety condition changed, stop and ask again. Move the active session to the main worktree on branch `main` before removal; if that is not possible, stop.
6. Remove the linked worktree without force, delete the local branch without force, then delete the exact confirmed remote branch. Before each step, ensure the target and safety checks still hold. On any error, stop immediately and report which steps completed and which remain. Never use force flags, silently discard changes, or substitute a different target.
