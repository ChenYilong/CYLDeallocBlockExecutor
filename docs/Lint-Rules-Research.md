# Lint research: turn each bug into a rule, and how to customise lint

Version 3, 2026-12-25. Repository data from `master` at `5d00991` and from [pull request 104](https://github.com/ChenYilong/CYLDeallocBlockExecutor/pull/104) at `4c0ff81`, which is **open and not merged**. Product facts come from the official documentation and public APIs, read on 2026-12-25.

How to read the claims:

- A linked claim was read in that source on 2026-12-25.
- "Run here" means the command was run on this repository on 2026-12-25.
- "Carried over" means it comes from version 2 of this report and was **not checked again**.
- "Not verified" means exactly that.

## Conclusions

1. **Write custom rules as files in the repository and run them in CI.** Use ast-grep for code patterns and a small script for "two files disagree". This works on any SonarCloud or Gitar plan, because it needs neither.
2. **SonarCloud has no documented way to hold your own rules.** It returns no rule templates for this organization. What you can do is choose and tune its built-in rules (from the Team or OSS plan), or import another tool's findings (only with CI-based analysis, not with the Automatic Analysis used today).
3. **Gitar can hold your own checks in plain language, but they are AI review, not lint.** Repository rules need Pro, Enterprise or the Open Source plan. Gitar cannot run ast-grep on a public repository.
4. **A test stays the first defence.** A rule catches one written shape of a mistake, not the mistake.

## Customise lint: from a bug to a rule

The layout below is the one pull request 104 adds. **None of it is on `master` yet.**

| Path | Content |
| :-- | :-- |
| `lint/sgconfig.yml` | Tells ast-grep where the rules (`rules/`) and the samples (`tests/`) are |
| `lint/rules/<id>.yml` | One rule per file |
| `lint/tests/<id>-test.yml` | The passing (`valid`) and failing (`invalid`) samples of that rule |
| `lint/README.md` | The rule list and the steps below in short form |
| `Tests/check-lint.sh` | Runs the samples, the rules and ShellCheck |
| `Tests/lint-tool.sh` | Downloads pinned tools and checks their SHA-256 |

### Which tool for which mistake

| The mistake is | Write |
| :-- | :-- |
| A fixed shape in one source file (Swift, Kotlin, TypeScript, JavaScript, Bash) | An ast-grep rule |
| Two files that disagree (versions, mirrored settings) | A script `Tests/check-*.sh` with a good and a bad sample |
| A shell pitfall that ShellCheck already knows | Nothing new: keep ShellCheck on every script |
| Dart or PowerShell | Not ast-grep's built-in [languages](https://ast-grep.github.io/reference/languages.html); see "Other linters" |
| Ordering, timing, object lifetime | A test; optionally a review hint for Gitar |

### Worked example: the lock that hung the main thread

**The bug.** A stored callback was removed while a lock was held. That released the block inside the lock, and a `deinit` of a captured object called back into the library and waited for the same lock forever. Fixed in `9c5dc7e` (one file) and `7585579` (the rest).

**Step 1. Write the failing test and fix the bug.** The fix pattern is to keep the old value alive past the unlock:

```swift
var dropped: [Entry] = []
defer { withExtendedLifetime(dropped) {} }
lock.lock(); defer { lock.unlock() }
dropped = entries
entries.removeAll { $0.key == key }
```

**Step 2. Name the wrong shape in one sentence.** "A collection of blocks loses elements inside a function that holds a lock and does not extend their lifetime."

**Step 3. Write the rule.** `lint/rules/swift-release-under-lock.yml`, copied from pull request 104:

```yaml
id: swift-release-under-lock
language: swift
severity: error
message: A stored callback is removed while a lock is held, so it can be released inside the lock; its deinit can call back and hang.
note: Keep the old value in a variable declared before the lock and release it after the unlock, with `defer { withExtendedLifetime(dropped) {} }` (lint/README.md).
files: ["CYLDeallocBlockExecutor/**/*.swift"]
rule:
  any:
    - pattern: $LIST.removeAll { $$$ }
    - pattern: $LIST.removeAll($$$)
    - pattern: $LIST.removeValue($$$)
    - pattern: $LIST = []
    - pattern: "$LIST = [:]"
    - pattern: $LIST = $LIST.filter { $$$ }
    - pattern: $LIST[$KEY] = nil
  inside:
    stopBy: end
    kind: function_declaration
    all:
      - has: { pattern: $LOCK.lock(), stopBy: end }
      - has: { pattern: "defer { $LOCK.unlock() }", stopBy: end }
      - not: { has: { pattern: withExtendedLifetime, stopBy: end } }
constraints:
  # Names of the collections that hold blocks, or objects whose last reference can end with the removal.
  LIST: { regex: "(Callbacks|callbacks|Entries|entries|Observers|observers|Handlers|handlers|Blocks|blocks|forwards)$" }
```

How to read it: `any` lists the ways to drop an element, `inside` limits them to functions that lock and do not use `withExtendedLifetime`, and `constraints` limits `$LIST` to the names that hold blocks. See the [rule configuration guide](https://ast-grep.github.io/guide/rule-config.html).

**Step 4. Write the failing and passing samples.** `lint/tests/swift-release-under-lock-test.yml` (from pull request 104, comments shortened):

```yaml
id: swift-release-under-lock
valid:
  - |
    func cancel(key: String) {
        var dropped: [Entry] = []
        defer { withExtendedLifetime(dropped) {} }
        lock.lock(); defer { lock.unlock() }
        dropped = entries
        entries.removeAll { $0.key == key }
    }
invalid:
  - |
    func cancel(key: String) {
        lock.lock(); defer { lock.unlock() }
        entries.removeAll { $0.key == key }
    }
  - |
    func replace(previous: UInt) {
        lock.lock(); defer { lock.unlock() }
        deallocCallbacks.removeValue(forKey: previous)
    }
```

[`ast-grep test`](https://ast-grep.github.io/guide/test-rule.html) reports a `valid` sample that matches as noise and an `invalid` sample that does not match as missed.

**Step 5. Prove it on the real history.** Run here with ast-grep 0.51.4 and the rule of pull request 104:

| Sources | Findings of this rule |
| :-- | --: |
| Before the first fix (`9c5dc7e^`) | 16 |
| After the first fix (`9c5dc7e`) | 9 |
| After the second fix (`7585579`) | 0 |
| `master` (`5d00991`) | 0 |

The lesson: had the rule existed with the first fix, the nine remaining places would have been listed the same day. Version 2 reported that a rule limited to the collections of the first fix would not have found them (carried over), so write the rule wide, read every finding, then narrow it.

**Step 6. Say what it misses.** From `lint/README.md`: a plain `lock.unlock()` instead of `defer`, a collection with another name, and a function that already uses `withExtendedLifetime` for one collection but not another. Version 2 also measured, on an earlier draft of the rule, 16 of 21 deliberately awkward rewrites going unreported; for the earlier Kotlin rule 13 of 17, and for a Bash `grep -q` pipe rule 12 of 14 (all carried over, on rule drafts that have changed since).

### Where the rule applies

`files:` is a list of globs and `ignores:` excludes paths ([reference](https://ast-grep.github.io/reference/yaml.html#files)). The reference says the paths are relative to the folder of `sgconfig.yml`; in pull request 104 that file is in `lint/`, yet globs written from the repository root match when the scan is started there (run here). After adding a rule, check that it reports on a bad sample in the real tree. `Tests/check-lint.sh` in pull request 104 also fails when a `files:` pattern matches no file, so a renamed folder cannot switch a rule off silently.

### Severity

ast-grep has `error`, `warning`, `info`, `hint` (the default) and `off`. **Only `error` makes `ast-grep scan` exit non-zero** ([severity](https://ast-grep.github.io/guide/project/severity.html)). `check-lint.sh` therefore rejects any rule without the line `severity: error`. You can raise or lower one rule for one run with `--error=<id>` or `--warning=<id>`.

### Suppressions

ast-grep, on the same line or the line above ([rules](https://ast-grep.github.io/guide/project/severity.html#ignore-linting-error)):

```swift
use(owner.takeUnretainedValue()) // ast-grep-ignore: swift-take-unretained-value -- the owner is alive here
```

- Always name the rule. A bare `ast-grep-ignore` silences every rule on that line. `ast-grep scan --error=no-suppress-all` rejects bare ones.
- `--error=unused-suppression` rejects comments that no longer suppress anything.
- Pull request 104 asks for ` -- ` before the reason. Run here: 0.51.4 suppresses with or without it, so this is a house style that nothing enforces.

ShellCheck ([directives](https://github.com/koalaman/shellcheck/wiki/Directive), [ignoring](https://github.com/koalaman/shellcheck/wiki/Ignore)):

```bash
# shellcheck disable=SC2034  # reason
```

A directive right after the shebang covers the whole file; elsewhere it covers the next command. Project-wide settings (`disable=`, `enable=`) go in `.shellcheckrc`. `--severity` sets the lowest level reported (`error`, `warning`, `info`, `style`; default `style`) ([manual](https://github.com/koalaman/shellcheck/blob/v0.12.0/shellcheck.1.md)).

### Run it locally and in CI

On the branch of pull request 104:

```bash
bash Tests/check-lint.sh                                   # everything, as CI does
AG=$(bash Tests/lint-tool.sh ast-grep)                     # the pinned ast-grep
"$AG" test -c lint/sgconfig.yml --skip-snapshot-tests      # samples only
"$AG" scan -c lint/sgconfig.yml --filter <id> .            # one rule
```

According to a comment in `check-lint.sh` (not tried here), ast-grep stops at the `._*` files that macOS keeps on an exFAT or network volume; the script therefore scans a clean copy, so use it there.

In CI, pull request 104 replaces the old `shellcheck` command of the ubuntu job in `.github/workflows/ci.yml` with `bash Tests/check-lint.sh`, and makes the same change in `Tests/run-local-ci.sh`. Under GitHub Actions the script emits annotations (`--format github`, [CLI](https://ast-grep.github.io/reference/cli/scan.html#format-format)). Exit codes of the script: 0 clean, 1 findings or a failed sample, 2 a tool could not run.

The download in `lint-tool.sh` allows only HTTPS, redirects included. Version 2 reported that without this SonarCloud's rule `shell:S6506` failed the quality gate of pull request 104 (carried over).

Both tools are pinned: ast-grep [0.51.4](https://github.com/ast-grep/ast-grep/releases/tag/0.51.4) and ShellCheck [0.12.0](https://github.com/koalaman/shellcheck/releases/tag/v0.12.0), each the latest release on 2026-12-25.

### Checklist for the next bug

1. Write the test that fails; fix the bug.
2. Pick the tool from the table above. If no fixed shape exists, stop here and say so in the pull request.
3. Add `lint/rules/<id>.yml` with `severity: error` and a one-line `files:` list.
4. Add `lint/tests/<id>-test.yml` with at least one `valid` and one `invalid` sample; take the invalid one from the code before the fix.
5. Run `bash Tests/check-lint.sh`, then run the rule on the commit before the fix: it must report there and be silent on the fix.
6. Add the rule to the table in `lint/README.md`.

## What pull request 104 does (not merged)

| Check | What it looks at | Findings on `master` (run here) |
| :-- | :-- | --: |
| `swift-release-under-lock` | The library sources | 0 |
| `swift-take-unretained-value` | Every `takeUnretainedValue()` in the library sources | 6 |
| `kotlin-weakhashmap-any-key` | `WeakHashMap` keyed by `Any` under `Android/` | 3 |
| `Tests/check-install-versions.sh` | Install instructions in Markdown name the release version | not run |
| ShellCheck 0.12.0 | Every `.sh` file | not run |

At `4c0ff81` the three ast-grep rules report nothing and their samples pass (run here). It gets there by fixing the Android owner tracking and by **suppressing** the six `takeUnretainedValue` findings on their lines:

- Two are the shared application object, which is never deallocated.
- Four are marked "crash risk during teardown; the fix is pending in pull request 101". Pull request 101 is still an open draft. **A green lint job does not mean these four are fixed.**

CI state when this was written: `shellcheck`, Node, Android, Flutter, SonarCloud and Gitar passed; the macOS jobs were pending.

## Measured: the same three rules in native linters

All numbers were run here on 2026-12-25 (macOS, arm64) with ast-grep 0.51.4, SwiftLint 0.65.1 and detekt 1.23.8. The native rules are prototypes in a scratch folder; they are not in the repository.

**Truth set.** For the lock rule: the functions that the fixes `9c5dc7e` and `7585579` changed to extend a removed block's lifetime. `tearDown()` is left out: before the fix it removed no lifecycle entry, the fix added that clearing. That leaves 15 functions before the first fix (`9c5dc7e^`) and 8 after it. Counts are per function, because SwiftLint reports one match per function here and ast-grep one per removal. For the `WeakHashMap` rule: 3 places in `AndroidBinding.kt` fixed by `f7f7f88` and 1 in `LifecycleRegistry.kt` fixed by `a2e12f3`.

### Lock rule

| Rule | Before `9c5dc7e` (of 15) | After it (of 8) | Other functions flagged before the fixes | Functions flagged on fixed code |
| :-- | --: | --: | --: | --: |
| ast-grep (pull request 104) | 15 | 8 | 0 | 0 |
| SwiftLint, version 1 | not scored | not scored | not scored | 2 |
| SwiftLint, version 2 (`withExtendedLifetime` anywhere in the function) | 13 | 8 | 2 | 1 |
| SwiftLint, version 3 (also `= x.filter`) | 15 | 8 | 2 | 1 |
| SwiftLint, version 4 (also requires `defer { unlock }`) | 15 | 8 | 0 | 0 |

Version 4 matches ast-grep, but only after four versions on the very code used for scoring, and by copying a condition of the ast-grep rule. It is not evidence that a SwiftLint regex would have been this good on the first day. The ast-grep rule was also written with this history in view; its number of drafts is not counted here.

### The other two rules

| Rule | ast-grep | Native | Result |
| :-- | :-- | :-- | :-- |
| `takeUnretainedValue()` | 6 findings on `master` | SwiftLint regex: 6 | The same. On the branch of pull request 104, SwiftLint still reports 6 because the suppressions there are written for ast-grep: a migration step, not a false positive |
| `WeakHashMap` keyed by `Any` | 3 on `master`, 0 on the fix | detekt custom rule: 3 and 0 | The same on every revision tried |
| Same, with detekt's built-in `ForbiddenImport` (no code) | | Flags 2 files on `master` | **Too coarse**: it flags the same 2 files on the fixed code, because it sees the import, not the key type |

The samples of pull request 104 give the same verdict in the native rules: every `invalid` sample is flagged and no `valid` sample is (1 and 2, 1 and 2, 3 and 4 samples).

### Cost

| | ast-grep | SwiftLint | detekt |
| :-- | :-- | :-- | :-- |
| Rule lines, without tests | 64 (3 rules) | 15 (2 rules, one very long regex) | 36 of Kotlin and 4 of configuration (1 rule) |
| Build step | none | none for regex rules | compile to a JAR: 33.5 s once, on a loaded machine |
| Run time, median of 5 | 0.02 s (3 rules, whole tree) | 0.09 s (2 rules, library folder) | 5.35 s (1 rule, `Android/`, includes JVM start) |
| Download | 54 MB binary | 36 MB binary | 81 MB JAR and a JDK |

The machine's load average was far above its core count during the timings, so compare the orders of magnitude only. SwiftLint ran here on a Mac with Xcode installed; a Linux run was not tried.

**What this does not show.** All three rules are purely syntactic and were first written for ast-grep; the detekt rule uses no type information. Equal results show that native linters can **copy** these rules, not what they could add beyond them.

### The native rules as run

`.swiftlint.yml`:

```yaml
only_rules:
  - custom_rules
custom_rules:
  release_under_lock:
    name: Release under lock
    regex: '\bfunc\b(?!(?:(?!\bfunc\b)[\s\S])*?withExtendedLifetime)(?:(?!\bfunc\b)[\s\S])*?\.lock\(\)\s*;?\s*defer\s*\{\s*\w+\.unlock\(\)(?:(?!\bfunc\b)[\s\S])*?\b\w*(?:[Cc]allbacks|[Ee]ntries|[Oo]bservers|[Hh]andlers|[Bb]locks|forwards)(?:\.(?:removeAll|removeValue)\b|\[[^\]\n]*\]\s*=\s*nil|\s*=\s*\[|\s*=\s*\w+\.filter\b)'
    excluded_match_kinds: [comment, doccomment, string]
    message: A stored callback is removed under a lock without extending its lifetime.
    severity: error
  take_unretained_value:
    name: takeUnretainedValue
    regex: '\.takeUnretainedValue\(\)'
    excluded_match_kinds: [comment, doccomment, string]
    message: takeUnretainedValue() retains its object; on a deallocating object that crashes.
    severity: error
```

detekt rule, `WeakAnyKey.kt`:

```kotlin
package cyl.lint

import io.gitlab.arturbosch.detekt.api.*
import org.jetbrains.kotlin.psi.*

class WeakHashMapAnyKey(config: Config) : Rule(config) {
    override val issue = Issue(javaClass.simpleName, Severity.Defect,
        "WeakHashMap with an Any key compares keys with equals().", Debt.TWENTY_MINS)

    private fun anyFirst(args: List<KtTypeProjection>) = args.firstOrNull()?.typeReference?.text in setOf("Any", "Any?")

    private fun report(element: KtElement) = report(CodeSmell(issue, Entity.from(element), issue.description))

    override fun visitTypeReference(typeReference: KtTypeReference) {
        super.visitTypeReference(typeReference)
        val element = typeReference.typeElement
        val type = (if (element is KtNullableType) element.innerType else element) as? KtUserType ?: return
        if (type.referencedName == "WeakHashMap" && anyFirst(type.typeArguments)) report(type)
    }

    override fun visitCallExpression(expression: KtCallExpression) {
        super.visitCallExpression(expression)
        if (expression.calleeExpression?.text != "WeakHashMap") return
        val declared = expression.getStrictParentOfTypeProperty()?.typeReference?.typeElement as? KtUserType
        val declaredAny = declared != null && declared.referencedName?.endsWith("Map") == true && anyFirst(declared.typeArguments)
        if (anyFirst(expression.typeArguments) || (expression.typeArguments.isEmpty() && declaredAny)) report(expression)
    }

    private fun KtElement.getStrictParentOfTypeProperty(): KtProperty? =
        generateSequence(parent) { it.parent }.filterIsInstance<KtProperty>().firstOrNull()
}

class CylRules : RuleSetProvider {
    override val ruleSetId = "cyl"
    override fun instance(config: Config) = RuleSet(ruleSetId, listOf(WeakHashMapAnyKey(config)))
}
```

It is packaged with a file `META-INF/services/io.gitlab.arturbosch.detekt.api.RuleSetProvider` containing `cyl.lint.CylRules`, activated by `cyl: WeakHashMapAnyKey: active: true`, and run with `--plugins cyl-rules.jar --disable-default-rulesets`.

## SonarCloud

### This project today

| Setting | Value | Source |
| :-- | :-- | :-- |
| Visibility | Public | [project API](https://sonarcloud.io/api/components/show?component=ChenYilong_CYLDeallocBlockExecutor) |
| Analysis | Automatic Analysis: no workflow step, no token | `.sonarcloud.properties` |
| Quality profiles | Built-in "Sonar way comprehensive" for every language analyzed | SonarCloud API |
| Quality gate | Built-in "Sonar way" | [gate API](https://sonarcloud.io/api/qualitygates/get_by_project?project=ChenYilong_CYLDeallocBlockExecutor&organization=chenyilong) |
| Dart | **Not analyzed**: Automatic Analysis excludes Dart and Objective-C | [Automatic analysis](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/automatic-analysis) |
| Subscription plan | Not visible from outside. **Not verified** | see below |

### What it can and cannot do with custom rules

| Question | Answer |
| :-- | :-- |
| Author a new rule in SonarCloud | **No documented way.** An unauthenticated query returns zero rule templates for this organization ([API](https://sonarcloud.io/api/rules/search?organization=chenyilong&is_template=true)), and I found no documentation page about writing custom rules |
| Turn built-in rules on or off, change severity or parameters | Only in a custom quality profile ([editing a profile](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-profiles/editing-a-custom-quality-profile)): not on the Free plan; on Team, Enterprise and the OSS plan ([plans](https://docs.sonarsource.com/sonarqube-cloud/administering-sonarcloud/managing-subscription/subscription-plans)) |
| Change the quality gate | Custom gates: same plan limit |
| Limit what is analyzed | `.sonarcloud.properties` (sources, inclusions, exclusions, duplication exclusions, encoding, a few language versions; no wildcards according to the [page](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/automatic-analysis), although this repository's file uses `**` patterns: **not verified** which is right) |
| Silence one finding | Mark it **False positive** or **Accept** it in the UI ([editing issues](https://docs.sonarsource.com/sonarqube-cloud/managing-your-projects/issues/editing)); in-line `NOSONAR` in [most languages](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-gates/tracking-inline-comments) |
| Ignore issues by file content or block | **Ignore Issues on Files / in Blocks** under Administration > General Settings > Analysis scope ([advanced exclusions](https://docs.sonarsource.com/sonarqube-cloud/managing-your-projects/project-analysis/setting-analysis-scope/advanced-exclusions)); whether Automatic Analysis applies them is **not verified** |
| Import ast-grep, ShellCheck or other findings under Automatic Analysis | **No.** "Import of external rule engine reports is not supported" ([source](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/automatic-analysis)) |
| Import them under CI-based analysis | **Yes**, see below |
| Manage an imported rule in SonarCloud | **No.** Imported rules do not appear in quality profiles; they are managed in the tool that produced them ([external reports](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/importing-external-issues/external-analyzer-reports)) |

### Importing findings (CI-based analysis only)

Three routes ([external reports](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/importing-external-issues/external-analyzer-reports)):

| Route | Property | Note |
| :-- | :-- | :-- |
| Named tools | for example `sonar.swift.swiftLint.reportPaths`, `sonar.kotlin.detekt.reportPaths`, `sonar.eslint.reportPaths` | ShellCheck and ast-grep are not in the list |
| [SARIF 2.1.0](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/importing-external-issues/importing-issues-from-sarif-reports) | `sonar.sarifReportPaths` | **Every imported issue is assigned to Security** |
| [Generic issue data](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/importing-external-issues/generic-issue-data) | `sonar.externalIssuesReportPaths` | You choose the software quality and severity |

The SARIF row matters. "Sonar way" requires a security rating of A on new code ([quality gates](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-gates/introduction-to-quality-gates)), so I infer that one new imported SARIF finding can fail the gate even when it is a style matter (not tried). `ast-grep scan --format sarif` produces SARIF 2.1.0 (run here). ShellCheck has [no SARIF output](https://github.com/koalaman/shellcheck/blob/v0.12.0/shellcheck.1.md), so it needs a converter.

### Steps for the owner

**A. See the plan (2 minutes).** SonarCloud > organization `chenyilong` > [billing and usage](https://docs.sonarsource.com/sonarqube-cloud/administering-sonarcloud/managing-subscription/viewing-billing-and-usage).

**B. Tune built-in rules, keeping Automatic Analysis (Team or OSS plan).**

1. Organization > Policies > Quality profiles > **Create new profile**: keep the type Language-specific and pick "Sonar way comprehensive" as parent profile ([creating](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-profiles/creating-a-quality-profile)).
2. Activate, deactivate or change the severity of rules.
3. Project > Policies > Quality profiles > **Language-specific** tab: select the profile for that language; it is saved automatically ([association](https://docs.sonarsource.com/sonarqube-cloud/managing-your-projects/project-analysis/quality-profile-association)).

**C. Show your lint findings in SonarCloud (not recommended now).**

1. Project > Administration > Analysis Method: turn Automatic Analysis **off**. Running both makes the CI analysis fail.
2. Add the `SONAR_TOKEN` secret and a workflow step with `SonarSource/sonarqube-scan-action` ([GitHub Actions](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/ci-based-analysis/github-actions-for-sonarcloud)).
3. Move the settings into `sonar-project.properties`, generate the report before the scan, and set one of the properties above.

What it costs:

- Pull requests from forks get no secret, so they need a second workflow ([same page](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/ci-based-analysis/github-actions-for-sonarcloud)).
- "Sonar way" also requires 80% coverage on new code. Automatic Analysis has no coverage; with CI-based analysis you should expect to have to supply coverage reports (**not verified** how the gate reacts without them).

The lint job already blocks the pull request, so the only gain is one dashboard.

## Gitar

### What it can and cannot do with custom rules

| Capability | Can it? | Plan | Source |
| :-- | :-- | :-- | :-- |
| Read `AGENTS.md`, `CLAUDE.md`, `.claude/rules/` in reviews | Yes, automatically | No plan stated | [customization](https://docs.gitar.ai/configuration/repository-config) |
| Review hints in `.gitar/review/*.md`, instructions in `.gitar/instructions/` | Yes | No plan stated on the page: **not verified** | same |
| Repository rules in `.gitar/rules/*.md` (comment, label, assign, suggest changes) | Yes | **Pro, Enterprise, Open Source** | [rules](https://docs.gitar.ai/features/rules), [plans](https://docs.gitar.ai/account-billing/plans) |
| Skills | Yes; also reads `.agents/skills/` | Pro and up | [skills](https://docs.gitar.ai/integrations/skills) |
| Run ast-grep or a repository script | **No on a public repository** (needs Enterprise and a private one) | | [rules](https://docs.gitar.ai/features/rules) |
| Make the `Gitar` check fail because of a finding | **No.** The check passes once processing finishes | | [block merges](https://docs.gitar.ai/features/code-review/block-merge) |
| Block a merge by finding severity | Yes, as a request-changes review that branch protection must enforce | **Pro and up** | same |
| Read failing CI logs and explain them | Yes | All paid plans | [CI failures](https://docs.gitar.ai/features/ci-failure-analysis), [plans](https://docs.gitar.ai/account-billing/plans) |
| Push fixes (`gitar auto-apply:on`) | Yes, cannot run tests | Pro and up | [auto-apply](https://docs.gitar.ai/features/code-review/auto-apply) |
| Learn from past reviews (Knowledge) | Yes | Enterprise | [knowledge](https://docs.gitar.ai/features/knowledge) |

Facts about this repository:

- `AGENTS.md` and `CLAUDE.md` are committed, so according to the documentation Gitar already reads them on every pull request.
- Gitar's comment on pull request 104 says "No rules evaluated", which fits a repository with no `.gitar/` folder.
- `master` has no branch protection and no ruleset (GitHub API), so a Gitar block would not stop a merge today.

The plan of this account is **not verified**. The [Open Source plan](https://docs.gitar.ai/account-billing/plans) includes everything in Pro for vetted public repositories.

### Steps for the owner

1. **Check the plan:** [app.gitar.ai](https://app.gitar.ai) > Billing. If it is not Pro, apply with the [open source form](https://forms.gle/uESzuYr2Wzs9zm4L7) linked from the plans page.
2. **Add a review hint** for what lint cannot express, for example `.gitar/review/ios-lifecycle.md` (an example, not tried):

   ```markdown
   # iOS lifetime
   - While a lock is held, nothing that can release a user's block may run.
   - During dealloc and teardown, do not turn the owner pointer back into a reference.
   ```

3. **Add a rule** (Pro or Open Source), for example `.gitar/rules/bug-fix-needs-test.md` (an example, not tried):

   ```markdown
   ---
   title: "A bug fix names its test and rule"
   type: check
   when: "The pull request title starts with fix:"
   actions: "Comment if the pull request does not name the failing test, and either a lint rule or why none is possible"
   ---
   ```

4. **Only if a Gitar finding should block:** set Settings > Configuration > Approvals > Block merges, **and** protect `master` so that reviews are required.

## Other linters, if ast-grep is not enough

| Linter | How a custom rule is written | Source |
| :-- | :-- | :-- |
| SwiftLint | Regex rules in its config (official builds), or Swift rules that need a custom build | [README](https://github.com/realm/SwiftLint#defining-custom-rules) |
| detekt | A Kotlin rule set packaged as a JAR | [extensions](https://detekt.dev/docs/introduction/extensions/) |
| ktlint | A rule set JAR | [custom rule set](https://github.com/ktlint/ktlint/blob/master/documentation/snapshot/docs/api/custom-rule-set.md) |
| ESLint | `no-restricted-syntax` with a selector, or a plugin | [selectors](https://eslint.org/docs/latest/extend/selectors), [custom rules](https://eslint.org/docs/latest/extend/custom-rules) |
| Dart analyzer | A plugin with custom diagnostics (Dart 3.10 and later) | [plugins](https://dart.dev/tools/analyzer-plugins) |
| PSScriptAnalyzer (PowerShell) | A rule function in a module, passed with `CustomizedRulePath` | [guide](https://learn.microsoft.com/en-us/powershell/utility-modules/psscriptanalyzer/create-custom-rule) |
| Semgrep | YAML rules; Dart and Bash are listed below full maturity | [languages](https://docs.semgrep.dev/supported-languages) |
| ast-grep with another grammar | A compiled tree-sitter library; since 0.50.0 it must be explicitly allowed | [custom language](https://ast-grep.github.io/advanced/custom-language.html) |

Recommendation: keep one tool (ast-grep) for this repository's own rules, and add a language's linter only when a real bug needs it. Turning on a linter's default rules brings many warnings (carried over; measured once, not reviewed).

## How much of the bug history can become rules

Carried over from version 2, one reader's judgement, **not re-checked**: of 113 fix commits since 2026-11-20, 15 (13%) could be single-file rules, 13 (12%) consistency scripts, 64 (57%) only tests, and 21 other (documents, examples, outside services). Read the share a rule can cover as roughly a quarter. A count run here today gives 114 commits whose subject starts with `fix`, so the base is about right.

## Not verified

- The SonarCloud plan and the Gitar plan of this account.
- Whether `.gitar/review/` works without a paid plan.
- The SARIF effect on the quality gate, and the gate without coverage reports.
- The example Gitar files.
- The share of false positives of the rules in daily work.
- The classification of the fix commits.
- Whether `.sonarcloud.properties` accepts wildcards, and whether Automatic Analysis applies Ignore Issues settings.
- How `check-lint.sh` behaves on an exFAT volume.
