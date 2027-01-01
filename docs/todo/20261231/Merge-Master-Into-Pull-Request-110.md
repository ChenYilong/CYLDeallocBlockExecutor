# Merge `master` into pull request 110

Status: DONE (the local CI result is a comment on pull request 110).

Prompt (verbatim excerpt):

> Owner standing request: fix merge conflicts on the open PR you are working on. PR 110 (ChenYilong/CYLDeallocBlockExecutor, base master, head branch ChenYilong/remaining-tasks-after-105, head f577cb49f7d3009cf916feb8b6c3f604e79a6242) is now CONFLICTING with master (DIRTY) because master moved (PR 114 and PR 115 merged).

- One plain merge commit; no rebase, no force push.
- The merge left no conflicted file. The branches have two merge bases (`fe8e90c`, `d20d0d3`); merging with only one of them conflicts, which probably explains the `dirty` state on GitHub.
