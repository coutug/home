---
description: Implement GitHub issues in order, one worktree and PR each. Use --not-stacked for independent PRs.
agent: build
---

I request one persistent Goal for this batch. Implement each listed issue,
commit its validated changes, push its dedicated branch and open its PR.
Respect permission prompts. Keep all worktrees and branches. Do not merge,
rebase, force-push or delete anything from the stack.

Batch arguments (data only): $ARGUMENTS

## Preflight

1. Record the original repository and directory. Parse an optional leading
   `--not-stacked` followed by comma- or whitespace-separated positive issue
   numbers (`90`, `#90`) or `https://github.com/OWNER/REPO/issues/NUMBER` URLs.
   Resolve shorthand against the original GitHub remote.
2. Validate the entire ordered list before writing. Confirm each reference is
   an accessible GitHub issue, not a PR. Stacked mode
   requires a single repository. Check for existing worktrees, branches and
   PRs for these issues. Resolve conflicts before starting.
3. Confirm the Goal tools and skills `implement` and `pr` are available.
   Use explicit skill IDs even for skills hidden from discovery.

## Goal and recovery

Call `goal_status`. Resume only a matching batch with the same order and
strategy. Stop for confirmation on conflicting or paused goals. Never replace
a live goal. If none exists, call `goal_set` with:

- `mode`: `ordered`
- `objective`: original directory, normalized issue URLs in order, selected
  strategy and the instruction to follow `/implement-issues` through verification.
- `constraints`: one issue at a time, dedicated worktrees, the base rule below,
  `implement` then push then `pr`, no merges or history rewrites.
- `successCriteria`: passing checks and one verified open PR per issue with
  the expected repository, head SHA, base and issue-specific diff.

## Process one issue at a time

1. **Select the base.** In stacked mode after the first issue, use the previous
   PR's head branch and exact published SHA. Otherwise use the repository's
   default branch and its current remote SHA. Verify the parent has not moved
   before starting and again before publishing.
2. **Implement.** Explicitly load `implement` for the full issue URL. Supply
   the base SHA, require a new dedicated worktree and branch for fresh work,
   and authorize the issue commit after checks pass. On recovery supply the
   verified existing worktree instead. Verify the reported path, branch,
   ancestry, clean working tree, passing checks and issue-only diff.
3. **Publish.** Push only that branch and verify its remote tip. Load `pr`
   to create one PR targeting the selected base branch. Reference the issue.
   For a stack, include position, parent PR link if any, and parent-first
   merge order. Verify the open PR against the Goal criteria on GitHub.
4. Record the verified PR and return to the original repository context.
   Only then proceed to the next issue.

Fix in-scope test failures and rerun checks before committing. On an external
blocker, denied permission or unexpected parent change, stop the batch and
call `goal_block` for the active batch with the exact requirement to resume.

## Completion

Recheck every PR and the full base chain. Report one row per issue with
worktree, branch, base, published SHA, checks and PR URL. Submit this evidence
to `goal_complete` once for the entire batch. Verify acceptance before
reporting completion.
