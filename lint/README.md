# Lint: quality profile and gate

`bash Tests/check-lint.sh` runs every linter; `core`, `dart` or `apple` runs one group. CI and `Tests/run-local-ci.sh` run all three.
Exit 0: clean. Exit 1: a finding the gate fails on, or a failed sample. Exit 2: a tool could not run.

## Profile and gate

[`profile.json`](profile.json) holds one rule set per language. It is the only place to change a severity:

| Severity | Effect |
| :-- | :-- |
| `error` | The gate fails |
| `warning` | Reported (annotation in CI); the gate fails only when a rule has more of them than `gate.max_warnings` allows |
| `off` | Not run |

The gate is `gate.fail_on` and `gate.max_warnings`: a limit per rule, 0 where none is given. A new warning fails the run; after fixing one, lower its limit (the run says so). `master` has no error finding and there is no baseline file, so every error finding is a new one.
Only the listed rules run; no linter's default set is enabled. A message that belongs to no listed rule (a parse error, a compiler error) is an error.

| Language | Tool and version | Runs in |
| :-- | :-- | :-- |
| this repository's bug patterns (`rules/`) | ast-grep 0.51.4 | `core` |
| Swift | SwiftLint 0.65.1 | `apple` (macOS) |
| Kotlin | detekt 1.23.8 (no type resolution) | `core` |
| TypeScript and TSX, JavaScript, ArkTS | ESLint 10.17.0, typescript-eslint 8.77.0 | `core` |
| shell | ShellCheck 0.12.0, severity `style` and up | `core` |
| PowerShell | PowerShell 7.5.4, PSScriptAnalyzer 1.25.0 | `core` |
| YAML | yamllint 1.38.0 | `core` |
| GitHub workflows | actionlint 1.7.12 | `core` |
| Python | ruff 0.17.8, `--isolated`, bug rules only | `core` |
| ArkUI (`struct`) | DevEco Studio `codelinter` (`Tests/lint-arkui.mjs`, rules in `arkui-code-linter.json5`) | local CI on a Mac with DevEco Studio; not on GitHub runners |
| WXML, WXSS | `Tests/lint-markup.mjs`: tags, quotes, braces and `property: value` only | `core` |
| Dart | `dart analyze` of Flutter 3.47.9 (`custom_lint` is archived); CI installs it by the digest of its archive, in the jobs `flutter` and `build`, as the publish job `pub-dev` does (`Tests/install-flutter.sh`) | `dart` |
| Objective-C | clang-tidy 23.1.8 | `apple` (macOS with Xcode) |

[`../Tests/lint-tool.sh`](../Tests/lint-tool.sh) downloads and checks the binaries; npm and pip check `eslint/package-lock.json` and `requirements/*.txt`.
Flutter is not downloaded: its framework revision must equal `dart.settings.flutterRevision`.

Not linted: Java and Objective-C++ (no file; the run stops if one appears), `docs/`. ArkUI `struct` files are not linted
on GitHub: DevEco Studio is downloaded with a Huawei login.

## Samples

Every rule that is not off has `tests/<language>/<rule>.bad.sample` and `.good.sample` (`/` in a rule id is `.`, `@` is dropped).
A run first checks that the bad one is reported and the good one is not. The `.sample` ending keeps them out of real scans, SonarCloud included.
The ast-grep rules use `tests/<id>-test.yml`.

## Repository rules (ast-grep)

| Rule | Where | Bug |
| :-- | :-- | :-- |
| `swift-release-under-lock` | `CYLDeallocBlockExecutor/` | a removed block released under the lock hung the main thread (`9c5dc7e`, `7585579`) |
| `swift-take-unretained-value` | `CYLDeallocBlockExecutor/` | retaining an owner that is being deallocated crashed (fixed in pull request 101) |
| `kotlin-weakhashmap-any-key` | `Android/` | equal owners shared one `WeakHashMap` entry |
| `Tests/check-install-versions.sh` | Markdown files | a release left old versions in install instructions |
| ShellCheck (in `profile.json`, not ast-grep) | every `.sh` file | `grep -q` behind a pipe under `pipefail` (`338c88b`) |

What the lock rule does not see: a removal after `let old = collection` in the same block when `old` is used after a plain `lock.unlock()` (also a use that does not keep the values, such as one in another branch), and a function that already uses `withExtendedLifetime` for one collection but not for another. A test stays the first defence.

## Add a rule for a new bug

1. Write the test that fails, and fix the bug.
2. If a platform linter already has a rule for it, add it to `profile.json` with its two samples.
3. If not and the mistake has a fixed shape in the source, add `lint/rules/<id>.yml` ([ast-grep rules](https://ast-grep.github.io/guide/rule-config.html)) with one `files:` line, a one-line list, its severity in `profile.json`, and `lint/tests/<id>-test.yml` with at least one `valid` and one `invalid` sample.
4. Run `bash Tests/check-lint.sh`, and run the rule on the commit before the fix: it must report there and stay silent on the fix.
5. If the mistake is two files that disagree, write a check script (as `Tests/check-install-versions.sh`) with a good and a bad sample under `lint/tests/`.

## Suppress one finding

On the line or the line above, with the rule and the reason:

```swift
use(owner.takeUnretainedValue()) // ast-grep-ignore: swift-take-unretained-value -- the owner is alive here: ...
// swiftlint:disable:next force_cast -- reason
```

Keep the ` -- ` before the reason. Others: `# shellcheck disable=SC2034  # reason`, `// eslint-disable-next-line <rule> -- reason`, `// ignore: <rule>` (Dart).
