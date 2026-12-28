# Lint for every platform and language: task log

## TODO (2026-12-26)

Owner order (group chat, 2026-12-26), verbatim:

> read https://github.com/ChenYilong/CYLDeallocBlockExecutor/blob/master/docs/Lint-Rules-Research.md in full (it is on master now), then add lint for all platforms and languages in the repository, working the way SonarCloud quality profiles and quality gates do: a per-language rule set with severities that can be tuned in one file, and a gate that fails the check on new findings. Cover every language the repo has: Swift and Objective-C (iOS), Kotlin and Java (Android), Dart (Flutter), TypeScript, JavaScript and TSX (React Native), ArkTS (HarmonyOS), JavaScript for Mini Program, shell (Bash) and PowerShell, plus YAML and the GitHub workflows where a tool exists. Use the report recommendation (a mix): ast-grep for this repository own bug-pattern rules (its PR 104 rules are the first batch, already on master), and each platform linter for its built-in checks (SwiftLint, Android Lint or detekt, dart analyze / custom_lint, ESLint, ShellCheck, PSScriptAnalyzer, actionlint). Pin every tool version and check its download digest, as PR 104 does. Each rule and each linter setting needs a failing and a passing sample under the test folder, and the script that runs them must exit non-zero on a finding. Wire it into Tests/check-lint.sh (or a new script with the same exit codes), into Tests/run-local-ci.sh and into one ci.yml job per platform only where needed, in the same commit. Do not touch SonarCloud or Gitar settings. Run the full local CI first, push once to a new branch (ChenYilong/lint-all-platforms), open a DRAFT pull request, and report: local CI table (local first, GitHub second), the rule count per language, the findings on master per linter, and what could not be done here (name it). Do not merge. Read docs/instructions/ci-cd.md in full before any CI operation.

## DONE (2026-12-26)

Profile and gate in `lint/profile.json`, runner `Tests/lint.mjs` behind `Tests/check-lint.sh [core|dart|apple]`; how it works: [`lint/README.md`](../lint/README.md).

| Language | Rules | Errors on `master` | Warnings on `master` |
| :-- | --: | --: | --: |
| ast-grep (Swift, Kotlin) | 3 | 0 | 0 |
| Swift | 7 | 3 | 21 |
| Objective-C | 7 | 0 | 0 |
| Kotlin | 7 | 0 | 0 |
| Java (no file) | 0 | not run | not run |
| Dart | 7 | 0 | 0 |
| TypeScript and TSX | 11 | 1 | 103 |
| JavaScript (React Native, Mini Program) | 10 | 2 | 0 |
| ArkTS | 5 | 0 | 0 |
| shell | ShellCheck defaults | 0 | 0 |
| PowerShell | 6 | 0 | 0 |
| YAML | 5 | 0 | 0 |
| GitHub workflows | 5 | 0 | 0 |

The 6 errors are fixed (3 unused names) or suppressed with a reason (3 `force_cast` in the lifecycle tests).
Rule settings chosen after the first run on `master`: `eqeqeq` allows `== null`, unused names that start with `_` are allowed.

Not done: no Java, Objective-C++, WXML, WXSS or Python linter; `HarmonyOS/entry/src/main/ets/pages/Index.ets` (ArkUI `struct`) is not linted and
DevEco `codelinter` was not run and is not wired; Flutter is pinned by framework revision, not by an archive digest;
`custom_lint` is archived, so Dart uses `dart analyze`; detekt runs without type resolution.

## TODO (2026-12-26, second commit)

Task from the coordinator, verbatim:

> Yes, push a second commit. The gate is part of what the owner asked for (lint like a SonarCloud quality gate), so a red SonarCloud gate on this PR is a defect of the PR. Fix the 6 reliability findings in the new lint scripts (read each finding with the SonarCloud issues API for pullRequest=106, do not guess), add a test that fails before and passes after where the finding is a behaviour, run the full local CI first, push once, and report the SonarCloud result and the local CI table. Do not merge. Keep the draft. If a finding is a false positive, say why on the PR instead of silencing it.

## DONE (2026-12-26, second commit)

The 6 findings (1 bug, 5 code smells) are fixed in `Tests/lint.mjs` and `Tests/lint-tool.sh`. None changes behaviour: the lint output is the
same before and after, so there is no new test. `javascript:S2871` sorted file paths, which are strings; the default order was correct, and
the sort now names its comparator. No finding was suppressed.

## TODO (2026-12-27, annotation escaping)

Task from the coordinator, verbatim:

> Owner order: merge all open PRs after CI is green. Before any merge: the unresolved review thread on Tests/lint.mjs (Gitar, workflow-command injection through unescaped lint output: f.file, f.message and f.rule in print(), and only newline is escaped) is a claim to verify. Reproduce it first with a failing test that uses a crafted file name or message containing %, CR, LF, :: and comma; then fix it (escape %, CR, LF, :: and comma in annotation fields), or reply on the thread with evidence it is not reachable. Run the full local CI, push once. Then report: the PR body gaps and any master findings you baselined or suppressed, and the count of checks that need a macOS runner. Do not merge. Keep the draft.

## DONE (2026-12-27, annotation escaping)

The Gitar finding is real: a file name with CR or LF put workflow commands on the runner's input, through both the annotation and the
plain log line of `Tests/lint.mjs`, and through the error text when a linter cannot read a file. The lines are now built in
`Tests/lint-annotation.mjs`; `Tests/test-lint-annotations.mjs` (run by `Tests/check-lint.sh core`) fails against the old code. An annotation
message escapes `%`, CR and LF; `:` and `,` are escaped in properties only, because the runner does not decode them in a message.
CI results are on the pull request.
