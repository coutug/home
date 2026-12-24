---
description: Implement GitHub issues in order, one worktree and PR each. Use --not-stacked for independent PRs.
agent: build
---

## Preflight

1. Validate the entire ordered list before writing. Confirm each reference is
   an accessible GitHub issue, not a PR. 
3. Confirm the Goal tools and skills `implement` and `pr` are available. These might not show up because of 'disable-model-invocation' configuration but still be available.

## Goal and recovery

Call `goal_set` with:

- `mode`: `ordered`
- `objective`: familiarise yourself with the current repo code if not already done. For each of the github issues in $ARGUMENTS, do the following steps:
  1. Use `implement` skill followed by the issue; Ex: <implement skill call> https://github.com/my-user/my-repo/issues/123
  2. Once the implementation is done and the tests are all passing, commit, push and use `pr` skill (use stacked pull requests if appropriate)
  3. Once the PR is open and ready for review, use opencode compaction and go back to step one with the next issue. If you are at the last issue of the list, ask the user if he wants to use the skill `cleanup` after merging PRs. If he says yes, use it for all the worktrees/branches you worked on.
