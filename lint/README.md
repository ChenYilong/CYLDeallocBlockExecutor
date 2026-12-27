# Lint rules

Each rule comes from a bug this repository had. `bash Tests/check-lint.sh` runs them, in CI (job `shellcheck`) and in `Tests/run-local-ci.sh`. It downloads pinned versions of ast-grep and shellcheck (`Tests/lint-tool.sh`) and needs no other setup.

| Rule | Where | Bug |
| :-- | :-- | :-- |
| `swift-release-under-lock` | `CYLDeallocBlockExecutor/` | a removed block released under the lock hung the main thread (`9c5dc7e`, `7585579`) |
| `swift-take-unretained-value` | `CYLDeallocBlockExecutor/` | retaining an owner that is being deallocated crashed (fixed in pull request 101) |
| `kotlin-weakhashmap-any-key` | `Android/` | equal owners shared one `WeakHashMap` entry |
| `Tests/check-install-versions.sh` | Markdown files | a release left old versions in install instructions |
| shellcheck 0.12.0 | every `.sh` file | `grep -q` behind a pipe under `pipefail` (`338c88b`) |

What the lock rule does not see: a removal after `let old = collection` in the same block when `old` is used after a plain `lock.unlock()` (also a use that does not keep the values, such as one in another branch), a collection whose name does not end in `callbacks`, `entries`, `observers`, `handlers`, `blocks` or `forwards`, and a function that already uses `withExtendedLifetime` for one collection but not for another. A test stays the first defence.

## Add a rule for a new bug

1. Write the test that fails, and fix the bug.
2. If the mistake has a fixed shape in the source, add `lint/rules/<id>.yml` ([ast-grep rules](https://ast-grep.github.io/guide/rule-config.html)). Limit it with `files:` to the folder where the shape is wrong.
   Give it `severity: error`, and give it one `files:` line, a one-line list: `check-lint.sh` fails for another severity and for a pattern that matches no file.
3. Add `lint/tests/<id>-test.yml`, with at least one `valid` and one `invalid` sample. `check-lint.sh` fails without it.
4. Run `bash Tests/check-lint.sh`, and run the rule on the commit before the fix: it must report there and stay silent on the fix.
5. If the mistake is two files that disagree, write a check script (as `Tests/check-install-versions.sh`) with a good and a bad sample under `lint/tests/`.

## Suppress one finding

On the line, with the rule and the reason:

```swift
use(owner.takeUnretainedValue()) // ast-grep-ignore: swift-take-unretained-value -- the owner is alive here: ...
```

Keep the ` -- ` before the reason. For shellcheck: `# shellcheck disable=SC2034  # reason`.
