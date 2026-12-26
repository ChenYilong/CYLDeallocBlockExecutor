# Lint research: turn each bug into a rule, and how to customise lint

Version 10, 2026-12-26. Repository data from `master` at `5d00991` (before pull request 104 was merged, unless another commit is named), [pull request 103](https://github.com/ChenYilong/CYLDeallocBlockExecutor/pull/103) (this report), and [pull request 104](https://github.com/ChenYilong/CYLDeallocBlockExecutor/pull/104) at `4c0ff81`, which is **merged** into `master` (`c618a77`). Product facts come from the official documentation, public repositories, and public APIs, read on 2026-12-25 and re-verified on 2026-12-26.

How to read the claims:

- A linked claim was read in that primary source on 2026-12-25 or 2026-12-26 (exceptions are labeled). Licence names come from the GitHub API (LLVM's from its licence file), and their links were checked to open.
- "Run here" means the command was run on this repository on 2026-12-25 (or 2026-12-26 where stated).
- "Carried over" means it comes from version 2 of this report and was **not checked again**.
- "Not verified" means exactly that.

## Conclusions

1. **Per platform or one rule set? A mix.** Rules are per language already: no rule text covers two languages. Keep **one engine (ast-grep) for this repository's own pattern rules** where it can parse the language, and add **each platform's own linter for its built-in and type-aware checks**. Write a native custom rule only where ast-grep cannot parse the code or the rule needs types. Details: "One rule set, or one linter per platform?".
2. **Porting today's rules to native linters gained nothing.** SwiftLint and detekt reached the same findings as the three ast-grep rules, with more work or more run time. This is measured, and it disagrees with the expectation that dedicated custom rules per platform would be better.
3. **SonarCloud has no way, that I found, to run a new bug-pattern rule of your own for Swift or Kotlin.** It returns [no rule templates](https://sonarcloud.io/api/rules/search?organization=chenyilong&is_template=true), and no way to create such a rule is documented or listed in its public API.
   - **Today, on this plan:** you can only adjust what its built-in rules report, for example by [marking a finding False positive or Accept](https://docs.sonarsource.com/sonarqube-cloud/managing-your-projects/issues/editing).
   - **Team plan:** adds [custom quality profiles and gates](https://docs.sonarsource.com/sonarqube-cloud/administering-sonarcloud/managing-subscription/subscription-plans) (turn built-in rules on or off) and, for JavaScript, TypeScript, C#, Java and Python only, dependency rules between parts of the code. For the free open source (OSS) plan the documentation disagrees with itself: the [plans page](https://docs.sonarsource.com/sonarqube-cloud/administering-sonarcloud/managing-subscription/subscription-plans) lists custom profiles and gates under OSS, while the [editing](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-profiles/editing-a-custom-quality-profile), [creating](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-profiles/creating-a-quality-profile) and [quality gates](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-gates/introduction-to-quality-gates) pages name only Team and Enterprise.
   - **CI-based analysis:** lets you [import reports from your own linter](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/importing-external-issues/external-analyzer-reports). SonarCloud shows the findings but does not run or manage those rules.
   - **Not possible or undocumented:** rule templates, your own secret patterns, your own Swift or Kotlin pattern rule.

   Details: "What it can and cannot do with custom rules".
4. **Gitar can hold your own checks in plain language, but they are AI review, not lint.** Repository rules need Pro, Enterprise or the Open Source plan. Gitar cannot run a linter on a public repository.
5. **A test stays the first defence.** A rule catches one written shape of a mistake, not the mistake.
6. **Do not pay for custom SonarCloud profiles or gates.** The Team plan has both (the owner read this on the organization's compare-plans page, and the [plans page](https://docs.sonarsource.com/sonarqube-cloud/administering-sonarcloud/managing-subscription/subscription-plans) agrees), but nothing here needs them yet. The organization is not on a paid plan. The 80% coverage condition is not evaluated today and paying would not add it, no gate blocks a merge today, and no rule or threshold that needs changing has been named. Whether SonarCloud's free open source (OSS) plan has them is unclear (the [plans page](https://docs.sonarsource.com/sonarqube-cloud/administering-sonarcloud/managing-subscription/subscription-plans) lists custom profiles and gates under OSS, while the [editing](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-profiles/editing-a-custom-quality-profile), [creating](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-profiles/creating-a-quality-profile) and [quality gates](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-gates/introduction-to-quality-gates) pages name only Team and Enterprise); the answer does not depend on it. Details: "Paid SonarCloud features: is it worth paying?".
7. **CodeGraph complements ast-grep and the platform linters; it replaces neither.** [`colbymchenry/codegraph`](https://github.com/colbymchenry/codegraph) (MIT, latest release [`v1.6.7`](https://github.com/colbymchenry/codegraph/releases/tag/v1.6.7)) is a local-first code knowledge graph and MCP server for AI coding agents — built to cut discovery tool calls and tokens processed (with a documented trade-off: larger persistent context occupancy in multi-turn sessions). It has **no custom bug-pattern lint engine**, though it does offer two CI-usable structural commands (`codegraph cycles` and `codegraph affected`) plus library/UI dead-code analysis. Use it alongside ast-grep and platform linters for cross-file/cross-language exploration and impact analysis (including Dart, ArkTS `.ets`, Objective-C, Swift↔ObjC, and React Native bridges). Details: "CodeGraph: token-saving code intelligence (and what it is not)" and "Head-to-head: CodeGraph vs ast-grep (including ast-grep-mcp)".

## Customise lint: from a bug to a rule

Pull request 104 added the layout below. It is on `master` (`c618a77`).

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
| PowerShell, Objective-C | Not among ast-grep's built-in [languages](https://ast-grep.github.io/reference/languages.html) or [`0.51.4` registry](https://github.com/ast-grep/ast-grep/blob/0.51.4/crates/language/src/registry.rs): the platform's own linter |
| Dart (`.dart`) | Compiled in ast-grep `0.51.4` default [`builtin-parser`](https://github.com/ast-grep/ast-grep/blob/0.51.4/crates/language/Cargo.toml) (omitted from the docs table; **not tested here**); keep `flutter analyze` / analyzer plugins for built-in and typed checks |
| ArkTS with `struct` (`.ets` pages) | ast-grep parses it only partly: the HarmonyOS linter, or its built-in rules only, otherwise a test |
| Needs to know a type | A type-aware rule of the platform's linter |
| Ordering, timing, object lifetime | A test; optionally a review hint for Gitar |
| Circular file imports, affected test selection | `codegraph cycles` (exits 1 on cycles) or `codegraph affected` (not tried here) |
| Cross-file / cross-language blast radius & agent exploration | CodeGraph (`codegraph_explore` / `codegraph impact`), not a lint rule |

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

On `master`:

```bash
bash Tests/check-lint.sh                                   # everything, as CI does
AG=$(bash Tests/lint-tool.sh ast-grep)                     # the pinned ast-grep
"$AG" test -c lint/sgconfig.yml --skip-snapshot-tests      # samples only
"$AG" scan -c lint/sgconfig.yml --filter <id> .            # one rule
```

According to a comment in `check-lint.sh` (not tried here), ast-grep stops at the `._*` files that macOS keeps on an exFAT or network volume; the script therefore scans a clean copy, so use it there.

In CI, pull request 104 replaces the old `shellcheck` command of the ubuntu job in `.github/workflows/ci.yml` with `bash Tests/check-lint.sh`, and makes the same change in `Tests/run-local-ci.sh`. Under GitHub Actions the script emits annotations (`--format github`, [CLI](https://ast-grep.github.io/reference/cli/scan.html#format-format)). Exit codes of the script: 0 clean, 1 findings or a failed sample, 2 a tool could not run.

The download in `lint-tool.sh` allows only HTTPS, redirects included. Version 2 reported that without this SonarCloud's rule `shell:S6506` failed the quality gate of pull request 104 (carried over).

Both tools are pinned: ast-grep [0.51.4](https://github.com/ast-grep/ast-grep/releases/tag/0.51.4) and ShellCheck [0.12.0](https://github.com/koalaman/shellcheck/releases/tag/v0.12.0), each still the latest release on 2026-12-26.

### Checklist for the next bug

1. Write the test that fails; fix the bug.
2. Pick the tool from the table above. If no fixed shape exists, stop here and say so in the pull request.
3. Add `lint/rules/<id>.yml` with `severity: error` and a one-line `files:` list.
4. Add `lint/tests/<id>-test.yml` with at least one `valid` and one `invalid` sample; take the invalid one from the code before the fix.
5. Run `bash Tests/check-lint.sh`, then run the rule on the commit before the fix: it must report there and be silent on the fix.
6. Add the rule to the table in `lint/README.md`.

## What pull request 104 added (merged)

| Check | What it looks at | Findings on `5d00991`, before the merge (run here) |
| :-- | :-- | --: |
| `swift-release-under-lock` | The library sources | 0 |
| `swift-take-unretained-value` | Every `takeUnretainedValue()` in the library sources | 6 |
| `kotlin-weakhashmap-any-key` | `WeakHashMap` keyed by `Any` under `Android/` | 3 |
| `Tests/check-install-versions.sh` | Install instructions in Markdown name the release version | not run |
| ShellCheck 0.12.0 | Every `.sh` file | not run |

At `4c0ff81` the three ast-grep rules report nothing and their samples pass (run here). It gets there by fixing the Android owner tracking and by **suppressing** the six `takeUnretainedValue` findings on their lines:

- Two are the shared application object, which is never deallocated.
- Four are marked "crash risk during teardown; the fix is pending in pull request 101". Pull request 101 is still an open draft. **A green lint job does not mean these four are fixed.**

CI state re-checked on 2026-12-26 (`4c0ff81`): 11 checks passed (`changes`, `shellcheck`, Node suites, Android, Flutter, Carthage, SwiftPM package release check, SPM + Example build, Lifecycle tests debug, SonarCloud Code Analysis, and Gitar); `Lifecycle tests (release)` was cancelled after 4h18m28s and `SPM remote consumer` was still pending. A cancelled check is not a pass: that attempt gave no release-mode result. A later attempt of the same run ([51760391204](https://github.com/ChenYilong/CYLDeallocBlockExecutor/actions/runs/51760391204)) passed all 11 jobs, release mode included. After the merge, `bash Tests/check-lint.sh` on the tree of pull request 103 with `master` merged in reports `lint: OK` over 25 scripts (run here).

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
| `takeUnretainedValue()` | 6 findings on `5d00991` (before the merge) | SwiftLint regex: 6 | The same. With the suppressions of pull request 104, SwiftLint still reports 6 because the suppressions there are written for ast-grep: a migration step, not a false positive |
| `WeakHashMap` keyed by `Any` | 3 on `master`, 0 on the fix | detekt custom rule: 3 and 0 | The same on every revision tried |
| Same, with detekt's built-in `ForbiddenImport` (no code) | | Flags 2 files on `master` | **Too coarse**: it flags the same 2 files on the fixed code, because it sees the import, not the key type |

The samples of pull request 104 give the same verdict in the native rules: every `invalid` sample is flagged and no `valid` sample is (1 and 2, 1 and 2, 3 and 4 samples).

### Cost

| | ast-grep | SwiftLint | detekt |
| :-- | :-- | :-- | :-- |
| Rule lines, without tests | 64 (3 rules) | 15 (2 rules, one very long regex) | 36 of Kotlin and 4 of configuration (1 rule) |
| Build step | none | none for regex rules | compile to a JAR: 33.5 s once, on a loaded machine |
| Run time, median of 5 | 0.02 s (3 rules, whole tree) | 0.09 s (2 rules, library folder) | 5.35 s (1 rule, `Android/`, includes JVM start) |
| Size on disk | 54 MB binary | 36 MB binary | 81 MB JAR and a JDK |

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
| Subscription plan | **Not a paid plan**: the answer says `"subscription":"FREE"` (read without login). `apache` gets the same word and `sonarsource` gets `PAID`, so it may not separate Free from OSS. **Free** is inferred from your notice that refuses custom profiles; the plan label on the organization page decides | [organization API](https://sonarcloud.io/api/navigation/organization?organization=chenyilong), which is not a documented API |

### What it can and cannot do with custom rules

The organization is not on a paid plan (Free inferred). None of the routes below lets you write a new bug-pattern rule for Swift or Kotlin that SonarCloud itself runs.

**What you can do today, on this plan.** These adjust existing rules or findings; none adds a check.

| You can | Note | Source |
| :-- | :-- | :-- |
| Mark a finding False positive or Accept | In the UI | [editing issues](https://docs.sonarsource.com/sonarqube-cloud/managing-your-projects/issues/editing) |
| Silence a line with `NOSONAR` | Most languages | [inline comments](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-gates/tracking-inline-comments) |
| Ignore issues by file content or block | **Ignore Issues on Files / in Blocks**, Administration > General Settings > Analysis scope. Whether Automatic Analysis applies them is **not verified** | [advanced exclusions](https://docs.sonarsource.com/sonarqube-cloud/managing-your-projects/project-analysis/setting-analysis-scope/advanced-exclusions) |
| Limit what is analyzed | `.sonarcloud.properties`. The page says no wildcards, this repository's file uses `**`: **not verified** which is right | [automatic analysis](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/automatic-analysis) |
| Add text to a built-in rule's description | It documents how you use the rule; it checks nothing. The page names no plan or permission; **not tried** | [viewing rules](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-rules/viewing-rules) |
| Add your own tags to rules | Needs the Administer Quality Profiles permission; it checks nothing. The page names no plan; **not tried** | [tags](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-rules/adding-tags-to-rule) |
| Switch a language to a smaller built-in profile | **Not verified** on Free | see "Choose between the built-in profiles" |

**What needs a paid or OSS plan.**

| Feature | What it lets you do | Plan | Source |
| :-- | :-- | :-- | :-- |
| Custom quality profile | Turn built-in rules on or off, change severity and parameters | **Team** and Enterprise (the owner confirmed Team on the compare-plans page, which needs a login). OSS: contradictory, see below | [plans](https://docs.sonarsource.com/sonarqube-cloud/administering-sonarcloud/managing-subscription/subscription-plans) |
| Custom quality gate | Your own thresholds | Same | [plans](https://docs.sonarsource.com/sonarqube-cloud/administering-sonarcloud/managing-subscription/subscription-plans) |
| Intended architecture | A file `sonar-architecture.json` in the repository says which parts may depend on which; other dependencies are reported | Team and Enterprise; the OSS list does not name it | [project architecture](https://docs.sonarsource.com/sonarqube-cloud/architecture-analysis/project-architecture), [plans](https://docs.sonarsource.com/sonarqube-cloud/administering-sonarcloud/managing-subscription/subscription-plans) |
| Architecture assertions | Your own "this code must not depend on that code" checks, defined once for the organization | Enterprise, open beta | [assertions](https://docs.sonarsource.com/sonarqube-cloud/architecture-analysis/architecture-assertions) |

The contradiction about OSS: the [plans page](https://docs.sonarsource.com/sonarqube-cloud/administering-sonarcloud/managing-subscription/subscription-plans) lists custom profiles and gates under the OSS plan, while the [editing](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-profiles/editing-a-custom-quality-profile), [creating](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-profiles/creating-a-quality-profile) and [quality gates](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-gates/introduction-to-quality-gates) pages name only Team and Enterprise. Ask Sonar before relying on it.

The two architecture features cover [C#, Java, JavaScript, Python and TypeScript](https://docs.sonarsource.com/sonarqube-cloud/architecture-analysis) only, so of this repository the TypeScript and JavaScript parts; not Swift or Kotlin. They check dependencies, not code patterns. Whether Automatic Analysis applies them is **not verified**.

**A route with no plan named: the security engine.** You can add your own sources, sanitizers, passthroughs and sinks to existing injection rules, as JSON under Project > Administration > General Settings > SAST Engine, for [Java, PHP, C#, Python, Kotlin and Go](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/security-engine-custom-configuration). It teaches built-in security rules about your functions; it is not a new rule. I did not check whether any of those rules applies to this library's web view code. Whether it is available on Free or applied by Automatic Analysis is **not verified** (the page says to check the analysis logs, which Automatic Analysis does [not provide](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/automatic-analysis)).

**What needs CI-based analysis** (not the Automatic Analysis used today, which [imports no external reports](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/automatic-analysis)). The pages name no plan.

| Import | Your own rules? | Source |
| :-- | :-- | :-- |
| Reports of SwiftLint, detekt, ktlint, Android Lint, ESLint | Whatever the tool reports | [external analyzer reports](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/importing-external-issues/external-analyzer-reports) |
| Generic format: your tool writes the rules and findings | Yes, with your rule names, descriptions and impacts | [generic issue data](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/importing-external-issues/generic-issue-data) |
| SARIF | Yes, but every issue counts as Security | [SARIF](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/importing-external-issues/importing-issues-from-sarif-reports) |

SonarCloud shows imported findings, but it does not run or manage those rules: they are [not on the Rules page and in no quality profile](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/importing-external-issues/external-analyzer-reports).

**Impossible or undocumented.**

| Want | State | Source |
| :-- | :-- | :-- |
| Create a rule from a template | No templates for any language tried, on this organization (read without login). The same empty answer for `sonarsource`, a paying organization, so it is not a matter of this plan | [rule search](https://sonarcloud.io/api/rules/search?organization=chenyilong&is_template=true) |
| Create a rule through the public API | The `api/rules` actions are `repositories`, `search`, `show`, `tags`, `update`; there is no `create` | [web services](https://sonarcloud.io/api/webservices/list) |
| Your own secret patterns | "Custom secret rules are not yet available on SonarQube Cloud. Support is planned." | [CLI secrets detection](https://docs.sonarsource.com/sonarqube-cli/analysis/secrets-detection) |
| Write your own Swift or Kotlin pattern rule | No documentation page found in the SonarQube Cloud index | [index](https://docs.sonarsource.com/sonarqube-cloud/llms.txt) |

To check your own bug patterns, use ast-grep or a platform linter in CI, as in the rest of this report.

### Importing findings (CI-based analysis only)

Three routes ([external reports](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/importing-external-issues/external-analyzer-reports)):

| Route | Property | Note |
| :-- | :-- | :-- |
| Named tools | for example `sonar.swift.swiftLint.reportPaths`, `sonar.kotlin.detekt.reportPaths`, `sonar.eslint.reportPaths` | ShellCheck and ast-grep are not in the list |
| [SARIF 2.1.0](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/importing-external-issues/importing-issues-from-sarif-reports) | `sonar.sarifReportPaths` | **Every imported issue is assigned to Security** |
| [Generic issue data](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/importing-external-issues/generic-issue-data) | `sonar.externalIssuesReportPaths` | You choose the software quality and severity |

The SARIF row matters. "Sonar way" requires a security rating of A on new code ([quality gates](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-gates/introduction-to-quality-gates)), so I infer that one new imported SARIF finding can fail the gate even when it is a style matter (not tried). `ast-grep scan --format sarif` produces SARIF 2.1.0 (run here). ShellCheck has [no SARIF output](https://github.com/koalaman/shellcheck/blob/v0.12.0/shellcheck.1.md), so it needs a converter.

### Steps for the owner

**A. See the plan.** It is not a paid one, and probably **Free**. To see it yourself, follow "View the organization, its plan, members and projects" below.

**B. Tune built-in rules, keeping Automatic Analysis (Team plan).** For the OSS plan the documentation contradicts itself: the [plans page](https://docs.sonarsource.com/sonarqube-cloud/administering-sonarcloud/managing-subscription/subscription-plans) lists custom profiles and gates under the OSS plan, while the [editing](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-profiles/editing-a-custom-quality-profile), [creating](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-profiles/creating-a-quality-profile) and [quality gates](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-gates/introduction-to-quality-gates) pages name only Team and Enterprise.

1. Organization > Policies > Quality profiles > **Create new profile**: keep the type Language-specific and pick "Sonar way comprehensive" as parent profile ([creating](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-profiles/creating-a-quality-profile)).
2. Activate, deactivate or change the severity of rules.
3. Project > Policies > Quality profiles > **Language-specific** tab: select the profile for that language; it is saved automatically ([association](https://docs.sonarsource.com/sonarqube-cloud/managing-your-projects/project-analysis/quality-profile-association)).

**C. Show your lint findings in SonarCloud (not recommended now).**

1. Project > Administration > Analysis Method: turn Automatic Analysis **off**. Running both makes the CI analysis fail.
2. Add the `SONAR_TOKEN` secret and a workflow step with `SonarSource/sonarqube-scan-action` ([GitHub Actions](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/ci-based-analysis/github-actions-for-sonarcloud)).
3. Move the settings into `sonar-project.properties`, generate the report before the scan, and set one of the properties above.

What it costs:

- Pull requests from forks get no secret, so they need a second workflow ([same page](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/ci-based-analysis/github-actions-for-sonarcloud)).
- "Sonar way" also defines 80% coverage on new code. It is not evaluated today, because Automatic Analysis has no coverage; with CI-based analysis you should expect to have to supply coverage reports (**not verified** how the gate reacts without them).

The lint job already blocks the pull request, so the only gain is one dashboard.

## Paid SonarCloud features: is it worth paying?

The two features in question, as SonarCloud shows them to the owner: assigning **custom quality profiles** and **custom quality gates** to projects. Read on 2026-12-25 without login or token; nothing was changed or bought.

### What is true for this project today

The built-in gate "Sonar way" is already applied, free. What is paid is **changing** the gate or the rule set.

| Gate condition on new code | Defined ([gate](https://sonarcloud.io/api/qualitygates/show?organization=chenyilong&name=Sonar%20way)) | Evaluated today ([status](https://sonarcloud.io/api/qualitygates/project_status?projectKey=ChenYilong_CYLDeallocBlockExecutor)) |
| :-- | :-- | :-- |
| Reliability rating A | Yes | Yes |
| Security rating A | Yes | Yes |
| Maintainability rating A | Yes | Yes |
| Security hotspots reviewed 100% | Yes | Yes (the project has no hotspot) |
| Duplicated lines at most 3% | Yes | Yes |
| **Coverage at least 80%** | Yes | **No** |

- **Coverage is not imported.** Automatic Analysis does [not support coverage information](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/automatic-analysis). On `master` (11,808 new lines) and on pull request 101 (1,231 when read) the gate lists five conditions, without coverage, and the lines to cover are 0. No CI job of this repository measures coverage either.
- Coverage needs [CI-based analysis](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/test-coverage/overview), on any plan. **Paying does not add it.**
- Duplication and coverage are also ignored for [fewer than 20 new lines](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-gates/introduction-to-quality-gates).
- **The gate passes with new issues.** When read, pull request 101 (a moving draft) had 7 new code smells and passed; I infer this is because the maintainability condition asks for a rating, not for zero issues ([issues API](https://sonarcloud.io/api/issues/search?componentKeys=ChenYilong_CYLDeallocBlockExecutor&pullRequest=101&resolved=false&ps=1)).
- **No gate blocks a merge today.** `master` has no branch protection and no ruleset (GitHub API).

### Plans and price

| | Free | Team | OSS |
| :-- | :-- | :-- | :-- |
| Price | 0 | [from $34 a month](https://www.sonarsource.com/plans-and-pricing/), up to 100k lines of private code | 0 |
| Custom quality profiles and gates | No | Yes (also confirmed by the owner on the compare-plans page) | Contradictory: listed on the plans page, but the editing, creating and quality gates pages name only Team and Enterprise |
| Intended architecture | No | Yes | Not named |
| Private projects | Up to 50k lines | Yes | None allowed |
| Branch analysis | Main branch only | Yes | Yes |
| Pull request analysis | Only towards the main branch | Yes | Yes |
| Members | 5 | Unlimited | Unlimited |

Source: [subscription plans](https://docs.sonarsource.com/sonarqube-cloud/administering-sonarcloud/managing-subscription/subscription-plans). The pricing page offers the OSS plan to "public, OSI-licensed" repositories; this repository is public and MIT. Only private code counts towards the Team limit, so I infer an organization with only public projects would pay the base price.

**For public projects,** the documented differences from Team that matter here are custom profiles and gates and, on Free, analysis of branches other than `master` and of pull requests towards them. OSS has all of these. Team features that the OSS list does not name were not compared.

**Open points before counting on the OSS plan:**

- The [sign-up page](https://docs.sonarsource.com/sonarqube-cloud/administering-sonarcloud/managing-subscription/signing-up-for-plan) describes choosing OSS when an organization is **created**, and the [plan change page](https://docs.sonarsource.com/sonarqube-cloud/administering-sonarcloud/managing-subscription/changing-plan) describes OSS to Free only. Moving this organization from Free to OSS is **not documented** there; ask Sonar. A second organization might mean moving the projects (not verified).
- The pricing page also reads "SonarQube Team Plan, free for your private projects up to 50k LOC", while the plans page and the owner's pages show no custom profiles or gates on Free. This conflict is unresolved.
- The plans page says legacy free organizations were moved to OSS, but your pages refuse custom profiles here.
- The [editing](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-profiles/editing-a-custom-quality-profile) and [creating](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-profiles/creating-a-quality-profile) pages say custom profiles are "only available in the Team and Enterprise plans", and the [gates page](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-gates/introduction-to-quality-gates) names the same two plans for custom gates, while the plans page lists both under OSS too. Ask Sonar this in the same message.
- The anonymous API lists 37 projects of the organization, all public. It cannot show private ones. Whether every project must have an open source licence is not verified.

### Can open source replace the paid features?

"Now" means: SonarCloud Free with Automatic Analysis, `flutter analyze` and tests in CI, Gitar, and a `shellcheck` job on some scripts. Since pull request 104 was merged, CI also runs ast-grep and ShellCheck on every script.

| Paid capability | What it gives | Now | Open source replaces it | Cost to build and keep | What is lost |
| :-- | :-- | :-- | :-- | :-- | :-- |
| Custom quality profile | Choose, tune or add SonarCloud's built-in rules, per language or for all languages at once; a severity change alters what the gate counts; a child profile follows its parent | Built-in "Sonar way comprehensive"; single findings can be marked False positive, Accept or `NOSONAR`. So far rule problems were handled without a custom profile: the `cyl_` naming issues are accepted (`.sonarcloud.properties`), `7885094` changed code for S8657, and pull request 104 changed code for S6506 (carried over) | **Partly**: each linter has its own rule file in the repository (`lint/`, `.swiftlint.yml`, detekt and ESLint configs) | One config per linter, kept by hand | It does not change what SonarCloud reports; no parent that updates itself across tools; no single screen |
| Custom quality gate | Own thresholds and conditions, such as [number of new issues above 0](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-gates/introduction-to-quality-gates) | "Sonar way", not blocking | **Partly, well enough here**: CI jobs as required checks; for "no new issue", a script that reads the public API and fails (free, but it relies on SonarCloud, so not open source alone) | A short script (not written) that must wait for the analysis of the head commit; branch protection | SonarCloud's own green or red does not follow your rule; new-code periods |

Whether each condition is evaluated today is in the first table of this section.

| Gate condition | What a custom gate could change | Open source replacement | Replaces | Cost | What is lost |
| :-- | :-- | :-- | :-- | :-- | :-- |
| No new bugs | Stricter or looser rating | Tests and linters | Partly | Exists, plus linter setup | Sonar's bug rules and ratings |
| No new vulnerabilities | Same | [CodeQL](https://docs.github.com/en/code-security/code-scanning/introduction-to-code-scanning/about-code-scanning-with-codeql) is free on public repositories (the engine has [its own terms](https://github.com/github/codeql-cli-binaries/blob/main/LICENSE.md), not an open source licence; Swift, Kotlin, JS/TS; not set up here); [Semgrep](https://github.com/semgrep/semgrep) (LGPL-2.1) | Partly; not tried | A workflow; triage | Coverage of Dart, shell and PowerShell differs |
| Limited technical debt | Rating or issue count | Linter complexity and style rules | **No** for the debt rating | Linter setup | The rating, the debt estimate and its history |
| All new hotspots reviewed | Percentage | Pull request review | **No** equivalent workflow | Manual | The review list and its status |
| Coverage at least 80% | Lower or remove it | `xcodebuild` code coverage, JaCoCo or Kover, `flutter test --coverage`, a JavaScript coverage tool, with [diff-cover](https://github.com/Bachmann1234/diff_cover) (Apache-2.0, `--fail-under`, reads Cobertura, JaCoCo and LCov) | **Yes**, and it is more than we have now | The largest item: coverage per platform, format conversion, one CI step each (not tried) | One dashboard |
| Duplication at most 3% | Another limit | [jscpd](https://github.com/kucherenko/jscpd) (MIT; lists Swift, Kotlin, Dart, TypeScript, Bash, PowerShell) | Partly: it has a threshold, but measures the whole tree, not only new code (not tried) | One CI step; exclusions like those in `.sonarcloud.properties` | New-code measure |

**Can open source replace SonarCloud's paid features fully? No.** It cannot reproduce the debt rating, the hotspot workflow, or a parent profile that SonarCloud keeps up to date. It does not need to: none of these is a reason to pay for this repository.

### Recommendation

| Feature | Pay? | Do instead |
| :-- | :-- | :-- |
| Custom quality profiles | **No** | Keep "Sonar way comprehensive"; put our own rules in the repository. If it reports too much, try a smaller built-in profile first (below). To turn off one built-in rule, the documented route is the Team plan; use the OSS plan only if Sonar confirms it has custom profiles |
| Custom quality gates | **No** | Keep "Sonar way". If "no new issue" should be enforced, use the CI script |
| Overall (Team has both features; you do not need them yet) | **No** | 1. Ask Sonar whether this organization can move to the OSS plan. 2. If merges should be blocked, protect `master` with required checks ([free for public repositories](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-protected-branches/about-protected-branches)); that setting is the owner's |

The owner's confirmation that Team has both features does not change the answer: this comparison already counted them as Team features.

**The answer would change if** one of these happens:

1. A private project needs more than the Free plan allows, or custom profiles or gates.
2. The OSS plan is refused, or does not include profile editing, **and** a built-in rule keeps reporting wrongly and cannot be handled with Accept or `NOSONAR`.
3. The project moves to CI-based analysis, the OSS plan is refused, and the 80% coverage condition then fails pull requests: lowering it needs a custom gate (inferred).

## SonarCloud how-to: the organization page and custom quality profiles

All steps below are **from the documentation, not performed**. Nothing in SonarCloud was changed.

**What you can do today without a paid plan:** view everything in the first part (billing and member management need organization admin rights). Editing custom profiles needs Team or Enterprise, or the OSS plan if Sonar confirms it includes editing.

### View the organization, its plan, members and projects

Source for this part unless another link is given: [Retrieving your organizations](https://docs.sonarsource.com/sonarqube-cloud/getting-started/viewing-organizations).

**List your organizations**

1. Open your account menu (top right).
2. Select **View all** at the bottom of **My Organizations**.
3. The **Organizations** page lists the organizations you are a member of. The `Admin` tag marks those you administer. From here you can also leave an organization and, with the permission, create, upgrade or delete one.

**Open one organization**, in any of these ways:

- Account menu > **My Organizations** > the organization.
- **My Projects** page > the organization link in the project list.
- By address: `https://sonarcloud.io/organizations/chenyilong` (EU region). This organization's projects and profiles are readable without login (public API).
- **Explore** in the top bar, or `https://sonarcloud.io/explore/projects`, then select the organization.

**What the organization page shows:** name and avatar; the navigation bar; the **organization key**; the **subscription plan**; and a button to the bound GitHub organization or account. To check the plan, read the plan label there.

Some entries need a specific permission.

| Menu entry | What it shows | Who |
| :-- | :-- | :-- |
| Projects | The organization's projects that you can access; signed in, this includes any private ones you may see | Depends on access |
| Issues | Issues of those projects | Members |
| Policies > License profiles | Allowed and forbidden dependency licences (Advanced Security) | |
| Policies > Rules | The rules available through the quality profiles | |
| Policies > Quality profiles | General and language-specific profiles | |
| Policies > Quality gates | The quality gates | |
| Billing and usage | The subscription; [lines of code and project count](https://docs.sonarsource.com/sonarqube-cloud/administering-sonarcloud/managing-subscription/viewing-billing-and-usage), with a per-project breakdown behind the project count | Admin |
| Members | The members; admins add and remove them | |
| Groups | User groups | |
| Permissions | Permissions of users and groups | |
| Permission templates | Default permissions for new projects | |
| Scoped organizations | Scoped organization tokens | |
| Webhooks | Webhooks | |
| Administration | Organization administration | Admin |

**Check the plan and members (for the owner):**

1. Open the organization and read the plan label (expected: Free; it may say OSS).
2. **Billing and usage** (admin): see the lines of code and the number of projects. The open points above ask about private projects.
3. **Members**: the Free plan allows [at most 5](https://docs.sonarsource.com/sonarqube-cloud/administering-sonarcloud/managing-subscription/subscription-plans). Admins add a member with **Add a member** and the exact e-mail address of someone who already signed up, and remove one through the three-dot menu > **Remove from organization's members** ([members](https://docs.sonarsource.com/sonarqube-cloud/administering-sonarcloud/managing-organization/users-and-permissions/organization-members)).

### Choose between the built-in profiles

There are [three](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-profiles/built-in-quality-profiles). Swift rule counts here, from the public API: core 28, extended 30, comprehensive 65.

| Profile | Activates |
| :-- | :-- |
| Sonar way core | Security rules; reliability from Medium severity; maintainability at Blocker only |
| Sonar way extended | Security rules; reliability from Low; maintainability from High |
| Sonar way comprehensive | Security rules; all recommended reliability and maintainability rules |

The documentation says core is every language's default. **This organization uses comprehensive as its default** (public API). The built-in page says comprehensive is the former "Sonar way" and existing organizations keep their profiles, which I infer is the reason.

To use another one for this project ([project profiles](https://docs.sonarsource.com/sonarqube-cloud/managing-your-projects/project-analysis/quality-profile-association), needs Administer on the project):

1. Project > **Policies** > **Quality profiles**, **Language-specific** tab.
2. Select another profile in the list for that language. It is saved automatically.

Or for several languages: **General** tab > **All** > **Use for this project** > **Set for all languages** or **Customize languages** > **Confirm**. The pages name no plan for this, and your notice refuses custom profiles only, so switching between built-ins may work on Free (**not verified**).

### General and language-specific profiles

- A **language-specific** profile holds chosen rules for one language.
- A **general** profile covers all or several languages at once: you pick security standards and one threshold each for Security, Reliability and Maintainability. It always inherits from Sonar way comprehensive ([understanding](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-profiles/understanding-quality-profiles)). For one language, the most recent assignment wins, general or not. Changes rule by rule and renaming of a general profile are done on the **Language-specific** tab, where it carries the label **General custom profile** ([editing](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-profiles/editing-a-custom-quality-profile)).

### Create a profile

From [Creating a quality profile](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-profiles/creating-a-quality-profile); needs the organization permission **Manage quality profiles**.

- **Extend (child, inherits):** Policies > Quality profiles > **Create new profile** > **Name** > type **Language-specific** > **Language** > **Parent profile** > **Create**. Or: parent's action menu > **Extend** > **New name** > **Extend**.
- **General:** **Create new profile** > **Name** > type **General profile** > **Next** > optional security standards > **Next** > set the three **Rule thresholds** sliders (**None** to **Info**; the defaults match core: Info, Medium, Blocker) > **Create**.
- **Copy (no inheritance):** action menu > **Copy** > **Name** > **Copy**.
- **From scratch:** as Extend, with **Parent profile** set to **None**.
- **Back up and restore:** action menu > **Back up** gives an XML file (any user can export). **Restore** > **Choose File** > **Restore** needs the permission; restoring over a profile of the same name only adds missing rules.

### Edit a profile

Source unless another link is given: [Editing a quality profile](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-profiles/editing-a-custom-quality-profile). It needs **Manage quality profiles**, or authorization for that one profile. Start at *organization* > **Policies** > **Quality profiles**.

**Standards and thresholds of a general profile**

1. **General** tab > find the profile under **In use** or **All** > action menu > **Edit**.
2. Change the security standards > **Next**.
3. Move the **Security**, **Reliability** and **Maintainability** sliders (**None** drops a quality; rules of the selected standards stay) > **Save**. Rules you activated one by one stay active.

**Activate rules** (any custom profile)

| Way | Steps |
| :-- | :-- |
| One rule, from the profile | **Language-specific** tab > profile row's action menu > **Activate more rules** (or open the profile > **Activate more** under **Rule breakdown**) > **Activate** on the rule's row > adjust parameters and severity if needed > **Activate** |
| One rule, from the rule | **Rules** page > open the rule > **Quality profiles** section at the bottom > **Activate** > choose the **Quality Profile** (preselected if the rule is active in all profiles but one) > adjust parameters > **Activate** |
| All inactive rules | Profile > **Rule breakdown** > **Activate more** > **Bulk Change** > **Activate in** *your profile* > confirm |
| From a comparison | [Compare two profiles](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-profiles/viewing-quality-profiles) and activate from the result |

Rules tagged `misra-` can be activated on Enterprise only.

**Deactivate rules** (any custom profile)

| Way | Steps |
| :-- | :-- |
| From the profile | **Language-specific** tab > profile > **Inheritance** section > the **X active rules** link > **Deactivate** on a rule's row |
| All active rules | Same list > **Bulk Change** > **Deactivate in** *your profile* |
| From the rule | **Rules** page > open the rule > **Quality profiles** section > **Deactivate** beside the profile |

**Change a rule's severity** (per software quality, in one profile)

- From **Rules**: in the filters, **Quality profile** section, select the profile > find the rule > **Change** > set the levels for Security, Reliability, Maintainability > **Save**.
- From the profile: **Language-specific** tab > the rule count in the **Rules** column > find the rule > **Change** > set the levels > **Save**.

The page gives three reasons: you disagree with the default; a new rule should start low without breaking the gate; or a rule should block the gate. A rule has one type but can affect several qualities; the customized severities map to the type severity, which decides the ratings. The mapping goes by priority: Security first, then Reliability, then Maintainability.

**Rule parameters.** The page documents setting them in the **Activate** dialog. A child whose parameter differs from the parent's counts as **overridden** ([understanding](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-profiles/understanding-quality-profiles)).

**Rename:** action menu > **Rename** > new name > **Rename**.

**Change or remove the parent** (language-specific only; a general profile cannot): profile > **Inheritance** section > **Change parent** > pick a parent or **None** > **Change**.

**Make a profile the default** ([default](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-profiles/changing-default-quality-profile)): language-specific: action menu > **Set as default**. General: **General** tab > **All** > action menu > **Set as default** > all or chosen languages > **Confirm**.

**Assign to projects** ([associating](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-profiles/associating-a-quality-profile-with-projects)): profile > **Projects** section > **Change projects** > **With**, **Without** or **All** tab > select > **Close**. General profile: action menu > **Assign projects** > select > **Assign** (this only adds).

**Permissions** ([granting](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-profiles/authorizing-other-users-to-manage-quality-profile)): profile page > **Permissions** section > **Grant permissions to more users** > choose a user or group > **Add**. That person can activate and deactivate rules, assign projects, change the parent, rename, and authorize others. The [plans page](https://docs.sonarsource.com/sonarqube-cloud/administering-sonarcloud/managing-subscription/subscription-plans) lists this delegation for **Enterprise only**, so on Team or OSS expect the organization permission only.

### How inheritance behaves

As [the page](https://docs.sonarsource.com/sonarqube-cloud/standards/managing-quality-profiles/understanding-quality-profiles) states it:

- A child is always a custom profile; its parent can be built-in or custom; hierarchies can have several levels.
- The child inherits the parent's **active** rules. Rules already active in the child are not changed when the relation is made.
- The child can activate more rules, deactivate inherited ones, and change parameters.
- "A rule activation or deactivation in the parent profile is reflected in the child profiles whatever the status (active or inactive) of the rule in the child profile." I read this as: a later change in the parent can undo your choice for that rule.
- A parameter change in the parent reaches the child unless the child overrode it.
- Inheriting from a built-in profile brings new rules, configuration changes and removal of deprecated rules automatically.

### What this changes

- **The recommendation does not change: do not pay.** The plan is not a paid one, and nothing on these pages adds a reason to pay.
- Corrected from version 5: the public API confirms that the plan is not a paid one; whether OSS includes custom profiles is now marked as conflicting; per-profile delegation is Enterprise only; a custom profile can also be one "general" profile for all languages.
- Possible free option to try before anything paid (**not verified** on Free): a smaller built-in profile for a noisy language.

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

## CodeGraph: token-saving code intelligence (and what it is not)

[`colbymchenry/codegraph`](https://github.com/colbymchenry/codegraph) is an MIT-licensed, local-first code knowledge graph and MCP server for AI coding agents. All facts below were read from its repository (`main` at `e0a0db7`, 2026-12-25; latest release [`v1.6.7`](https://github.com/colbymchenry/codegraph/releases/tag/v1.6.7), 2026-11-30, 114 commits behind `main`), GitHub API metadata, and documentation on 2026-12-26. **CodeGraph was not installed or run on this repository.**

### How it works

- Parses source files locally with tree-sitter into a SQLite database (`.codegraph/codegraph.db`) with FTS5 full-text search ([README](https://github.com/colbymchenry/codegraph/blob/main/README.md)).
- A compiled **Rust kernel** parses 20 languages (TypeScript, JavaScript, Java, Python, Go, C, C++, Rust, C#, Ruby, PHP, Swift, Kotlin, Scala, Dart, R, Lua, Luau, plus Metal/CUDA on the C++ path); remaining languages and files with syntax errors fall back per-file to the portable engine ([README](https://github.com/colbymchenry/codegraph/blob/main/README.md)).
- Auto-syncs via native OS file watchers (FSEvents, inotify, ReadDirectoryChangesW; default 2 s debounce, tunable with `CODEGRAPH_WATCH_DEBOUNCE_MS`) and catches up on MCP reconnect ([README](https://github.com/colbymchenry/codegraph/blob/main/README.md)).
- Ships standalone installers with a bundled Node runtime (macOS/Linux/Windows, x64/arm64), an npm package (`@colbymchenry/codegraph`), and an embeddable library (requires Node 22.5+ for built-in `node:sqlite`) ([README](https://github.com/colbymchenry/codegraph/blob/main/README.md), [`package.json`](https://github.com/colbymchenry/codegraph/blob/main/package.json)). Releases after July 2026 carry npm provenance and SLSA v1.0 Build Level 2 attestations ([README](https://github.com/colbymchenry/codegraph/blob/main/README.md#verified-releases)).
- **Telemetry:** anonymous aggregate usage telemetry is offered on by default during interactive install (no code, paths, symbol names, queries, or IPs documented; ingest worker source is public). Turn off with `codegraph telemetry off`, `CODEGRAPH_TELEMETRY=0`, `DO_NOT_TRACK=1`, or `--no-telemetry` on the MCP server ([`TELEMETRY.md`](https://github.com/colbymchenry/codegraph/blob/main/TELEMETRY.md)).
- **Hosted product:** the README advertises a waitlist/early-beta hosted PR review platform (`getcodegraph.com`). Availability and pricing are **not verified**.

### Token-saving functions (and the measured trade-offs)

By default, CodeGraph's MCP server exposes **one tool**, `codegraph_explore` — keeping tool definitions small and steering agents away from repetitive `grep`/`glob`/`Read` loops. Narrower tools (`codegraph_search`, `codegraph_callers`, `codegraph_callees`, `codegraph_impact`, `codegraph_node`, `codegraph_files`, `codegraph_status`) remain available via `CODEGRAPH_MCP_TOOLS` or the CLI ([README](https://github.com/colbymchenry/codegraph/blob/main/README.md#mcp-tools), [`src/mcp/tools.ts`](https://github.com/colbymchenry/codegraph/blob/main/src/mcp/tools.ts)).

| Benchmark (from CodeGraph's own repo) | Setup | Result reported |
| :-- | :-- | :-- |
| 7-repo README benchmark (2026-08-05) | Claude Opus 4.8, 1 architecture question, median of 4 runs/arm, CLI blocked in both arms | **88% fewer tool calls, 53% faster, 62% fewer tokens processed, 44% cheaper, 0 file reads** (Swift/Alamofire: 4 vs 33 calls, 59% fewer tokens, 57% cheaper; Gin: 52% fewer tokens, ~even cost) ([README](https://github.com/colbymchenry/codegraph/blob/main/README.md#benchmark-results)) |
| Residual context occupancy (2026-08-05) | `claude-sonnet-5`, 3-turn sessions, same 7 repos | **~80% more retrieval context still resident** at session end (e.g. VS Code: 67k vs 18k tokens) because one dense verbatim payload stays in the window instead of small evicted reads ([`residual-context-occupancy.md`](https://github.com/colbymchenry/codegraph/blob/main/docs/benchmarks/residual-context-occupancy.md)) |
| 37-cell A/B matrix (2026-05-24, v0.9.4) | Single flow question across languages × S/M/L | **76% fewer file reads** (159 → 38), 41% fewer tool calls, mean 38 s vs 48 s, **but cost $15.4 vs $13.8** (slightly higher on short <10-call flows where fixed MCP overhead was not amortized) ([`codegraph-ab-matrix.md`](https://github.com/colbymchenry/codegraph/blob/main/docs/benchmarks/codegraph-ab-matrix.md)) |

**What this means here:** fewer tokens *processed* does not mean a smaller persistent window footprint in long sessions, and short single-file questions on small repos (198 counted source files outside `docs/` here) may not recoup fixed MCP overhead. Neither metric has been measured on this repository.

### Lint and structural-analysis functions

**CodeGraph is not a linter and has no custom bug-pattern rule engine.** It has no YAML/plugin pattern rules, no AST-rule test harness, no severity levels, and no inline suppressions (`ast-grep-ignore`, `NOSONAR`, `swiftlint:disable`).

What structural and CI-adjacent checks it *does* include:

| Feature | Surface | What it checks | Source |
| :-- | :-- | :-- | :-- |
| `codegraph cycles [path]` | CLI (`--json`), library (`findCircularDependencies`) | Strongly connected components of circular file imports (Tarjan's algorithm); **exits 1 when any cycle exists** | [`src/graph/file-cycles.ts`](https://github.com/colbymchenry/codegraph/blob/main/src/graph/file-cycles.ts), [`src/bin/codegraph.ts`](https://github.com/colbymchenry/codegraph/blob/main/src/bin/codegraph.ts) |
| `codegraph affected [files...]` | CLI (`--stdin`, `--depth`, `--filter`, `--cross-tier`, `--json`) | Transitive import dependencies to select test files affected by a diff | [README](https://github.com/colbymchenry/codegraph/blob/main/README.md#codegraph-affected) |
| `codegraph impact` / `callers` / `callees` / `implementations` | CLI, MCP (`codegraph_explore` inline or opt-in tools) | Blast radius, dynamic-dispatch hops, and type hierarchy before editing | [README](https://github.com/colbymchenry/codegraph/blob/main/README.md#cli-reference) |
| Dead-code & island detection (`buildDeadCodeReport`) | Library API and `codegraph ui` only (**gated behind `CODEGRAPH_UI=1`**, not in default releases) | Unreferenced symbols after subtracting exported, test, generated, abstract, decorated, overriding, and framework-hook symbols; **not** a standalone CLI lint command or MCP tool | [`src/graph/dead-code.ts`](https://github.com/colbymchenry/codegraph/blob/main/src/graph/dead-code.ts), [`src/bin/viewer-gate.ts`](https://github.com/colbymchenry/codegraph/blob/main/src/bin/viewer-gate.ts) |

### Fit for `CYLDeallocBlockExecutor`

- **Strong language & bridge overlap (for code intelligence):** full support for Swift, Kotlin, Dart, TypeScript, JavaScript, and ArkTS (`.ets`, including `@Component`/`@ComponentV2`, ArkUI decorators, `build()` trees, `router.pushUrl`, and ohpm `file:` imports); partial support for Objective-C (`.m`, `.mm`, `.h`). It also bridges **Swift ↔ ObjC**, **React Native legacy bridge / TurboModules / Fabric / Paper / native→JS events**, and **Expo Modules** ([README](https://github.com/colbymchenry/codegraph/blob/main/README.md#mixed-ios--react-native--expo-bridging)).
- **Missing languages in this repository:** **Bash/shell (`.sh`), PowerShell (`.ps1`), and WeChat Mini Program markup (`.wxml`/`.wxss`/`.wxs`)** are not in CodeGraph's supported languages list.
- **Filesystem caveat:** CodeGraph warns that SQLite WAL mode may fall back and block reads on network shares (and WSL2 `/mnt`); keep `.codegraph/` on a local disk ([README](https://github.com/colbymchenry/codegraph/blob/main/README.md#troubleshooting)).
- **Agent config edits:** `codegraph install` writes a marker-fenced section into `AGENTS.md` / `CLAUDE.md` / `GEMINI.md` / `QWEN.md` and adds auto-allow permissions unless `--no-permissions` is passed ([README](https://github.com/colbymchenry/codegraph/blob/main/README.md#quick-start)). Since this repository commits `AGENTS.md` and `CLAUDE.md`, run any trial deliberately (for example `--print-config` first or project-local opt-in).

### Comparison with every tool in this report

| Tool | Primary job | Custom bug-pattern rules? | Type / cross-file graph? | Token-saving agent role | CI gate in this repo? |
| :-- | :-- | :-- | :-- | :-- | :-- |
| **CodeGraph** | Pre-indexed code knowledge graph (MCP/CLI) | **No** (no rule engine) | Cross-file AST graph + dynamic/bridge heuristics (no full compiler type-checker) | **Yes** — cuts discovery calls/tokens processed (higher residual window occupancy in multi-turn sessions) | Optional (`cycles` exits 1, `affected` selects tests); **not set up** |
| **ast-grep** (+ `ast-grep-mcp`) | Structural pattern lint & rewrite | **Yes** (YAML rules + `ast-grep test`) | Single-file AST (no cross-file graph or types) | Targeted rule authoring/testing via MCP (`dump_syntax_tree`, `test_match_code_rule`, `find_code_by_rule`) | Yes (`Tests/check-lint.sh`, from PR #104) |
| **Platform linters** (SwiftLint, detekt, Android Lint, ESLint, Dart analyzer, PSScriptAnalyzer, `codelinter`, ShellCheck) | Built-in & native custom checks | Yes (except ShellCheck & unverified `codelinter`) | Yes in some (detekt experimental, Android Lint, typescript-eslint, Dart analyzer) | Narrow error output for specific languages | `flutter analyze` and `shellcheck` today; others planned |
| **SonarCloud** | Cloud static analysis, quality gate, debt/hotspots | **No** Swift/Kotlin custom pattern rules (Team adds custom built-in profiles/gates) | Yes (per Sonar analyzer; excludes Dart under Automatic Analysis) | None (PR decoration / API) | Runs via Automatic Analysis (not blocking `master`) |
| **Gitar** | AI PR review & plain-language rules | Plain-language AI review (Pro/Enterprise/OSS), **not lint**; cannot run scripts on public repos | LLM-based review + repo instructions | Summarizes PRs and explains CI failures | Check passes on completion (not blocking `master`) |

**Takeaway:** keep CodeGraph strictly in the **complement** column — it replaces repetitive file exploration and adds cross-language bridge tracing plus optional `cycles`/`affected` CI helpers, while ast-grep, ShellCheck, and platform linters stay responsible for every lint rule.

## Head-to-head: CodeGraph vs ast-grep (including `ast-grep-mcp`)

All facts below were verified from primary sources on 2026-12-26: `colbymchenry/codegraph` (`v1.6.7` / `main` at `e0a0db7`), `ast-grep/ast-grep` (`0.51.4`), and `ast-grep/ast-grep-mcp` (`db0ab09`).

### 1. Token-saving and context efficiency

| Aspect | CodeGraph (`codegraph_explore`) | ast-grep + `ast-grep-mcp` |
| :-- | :-- | :-- |
| Default MCP surface | **1 tool** (`codegraph_explore`); 7 narrower tools unlisted unless enabled via `CODEGRAPH_MCP_TOOLS` ([`src/mcp/tools.ts`](https://github.com/colbymchenry/codegraph/blob/main/src/mcp/tools.ts)) | **4 tools**: `dump_syntax_tree`, `test_match_code_rule`, `find_code`, `find_code_by_rule` ([`main.py`](https://github.com/ast-grep/ast-grep-mcp/blob/main/main.py)) |
| Context returned per call | Verbatim symbol source grouped by file + call paths (incl. dynamic dispatch) + blast-radius summary, replacing multi-step `grep`/`Read` loops | Exact AST match snippets/locations (optionally capped via `max_results`, default `0` = unlimited) or a snippet's syntax tree |
| File outline / summary | `codegraph files` + `codegraph node` (symbol metadata or full file with dependents) | `ast-grep outline` CLI (`ast-grep-outline` crate in `0.51.4`), not exposed in `ast-grep-mcp` |
| Measured token / cost benchmarks | **Published (self-reported, 2026-08-05):** 7-repo Opus 4.8 single-question benchmark: **88% fewer tool calls, 53% faster, 62% fewer tokens processed, 44% cheaper, 0 file reads** ([README](https://github.com/colbymchenry/codegraph/blob/main/README.md#benchmark-results)). **Trade-offs:** 3-turn `claude-sonnet-5` sessions left **~80% more retrieval context resident** (e.g. VS Code 67k vs 18k tokens) ([occupancy](https://github.com/colbymchenry/codegraph/blob/main/docs/benchmarks/residual-context-occupancy.md)); 37-cell `v0.9.4` matrix cut reads 76% but cost **$15.4 vs $13.8** on short <10-call flows ([matrix](https://github.com/colbymchenry/codegraph/blob/main/docs/benchmarks/codegraph-ab-matrix.md)) | **Not published / not verified:** neither `ast-grep` nor `ast-grep-mcp` publishes a multi-repo agent token/cost benchmark |
| Measured on this repository? | **No** (not installed or run here) | **No** (`ast-grep-mcp` not run; CLI lint rules measured in 0.02 s) |

### 2. Lint and bug-pattern enforcement

| Capability | CodeGraph | ast-grep (`sg`) |
| :-- | :-- | :-- |
| Custom bug-pattern rules (e.g. `swift-release-under-lock`, `kotlin-weakhashmap-any-key`) | **No** — no rule DSL, YAML rules, or pattern matcher | **Yes** — YAML rules with `pattern`, `kind`, `inside`/`has`, `constraints`, `any`/`all`/`not` |
| Automated rewriting / codemod autofix | **No** | **Yes** — `fix`, `transform`, `rewriter`, `--update-all`, `--interactive` ([rewrite guide](https://ast-grep.github.io/guide/rewrite-code.html)) |
| Rule unit-test harness | **No** | **Yes** — `ast-grep test` with `valid`/`invalid` YAML samples and snapshots |
| Severity levels & inline suppressions | **No** | **Yes** — `error`/`warning`/`info`/`hint`/`off`, `ast-grep-ignore: <id>`, `--error=no-suppress-all`, `--error=unused-suppression` |
| Circular file imports | **Yes** — `codegraph cycles` (Tarjan SCC, `--json`, exits `1` on cycles) | **No** (no cross-file import graph) |
| Diff-based affected test selection | **Yes** — `codegraph affected` (`--stdin`, `--cross-tier`, `--filter`, `--json`) | **No** |
| Dead-code / unreachable symbol analysis | **Partial** — `buildDeadCodeReport` exists in the library API and `codegraph ui` (**gated behind `CODEGRAPH_UI=1`**), not as a CLI lint command or MCP tool | **No** (cannot reason about cross-file callers) |
| Cross-file blast radius & dynamic dispatch | **Yes** — `codegraph impact` / `callers` / `callees` / `implementations` | **No** (single-file AST only) |
| Full compiler type checking | **No** (AST + heuristic/framework resolvers only) | **No** |

### 3. Language and file-type coverage in this repository

Counts outside `docs/` on this branch before `master` was merged into it (2026-12-26). `ast-grep` column checked against [`0.51.4` `registry.rs`](https://github.com/ast-grep/ast-grep/blob/0.51.4/crates/language/src/registry.rs) and `builtin-parser` default feature in [`crates/language/Cargo.toml`](https://github.com/ast-grep/ast-grep/blob/0.51.4/crates/language/Cargo.toml); `CodeGraph` column checked against [README](https://github.com/colbymchenry/codegraph/blob/main/README.md#supported-languages) and [`codegraph-kernel/src/langs.rs`](https://github.com/colbymchenry/codegraph/blob/main/codegraph-kernel/src/langs.rs) on `main` (`e0a0db7`).

| Language / file type | Files outside `docs/` | CodeGraph | ast-grep (`0.51.4`) |
| :-- | --: | :-- | :-- |
| Swift (`.swift`) | 31 | **Full** (Rust kernel) | **Built-in** (PR #104 runs 2 Swift rules; `main.swift` had 13 parse error nodes on `master`) |
| Objective-C (`.m`, `.h`; 0 `.mm`) | 8 | **Partial** (classes, protocols, methods, `#import`, message sends; `objc` grammar in `langs.rs` on `main`) | **No** (`.h` maps to C, not Objective-C) |
| Kotlin (`.kt`, `.kts`) | 36 | **Full** (Rust kernel) | **Built-in** (`.kt`, `.ktm`, `.kts`; PR #104 runs 1 Kotlin rule) |
| Dart (`.dart`) | 15 | **Full** (Rust kernel) | **Built-in in `0.51.4` source** (`tree-sitter-dart` `0.3.0` in default `builtin-parser`, omitted from the docs table; **not tested here**) |
| ArkTS / HarmonyOS (`.ets`) | 4 | **Full** (ArkUI `@Component`/`@ComponentV2`, decorators, `build()`, `router.pushUrl`, ohpm `file:` imports; `arkts` grammar in `langs.rs` on `main`) | **No** (parsed as TS on `master`: `Index.ets` had 14 error nodes) |
| TypeScript / JavaScript (`.ts`, `.tsx`, `.js`, `.mjs`) | 76 | **Full** (Rust kernel) | **Built-in** (`.ts`/`.cts`/`.mts`, `.tsx`, `.js`/`.cjs`/`.mjs`/`.jsx`) |
| RN / Expo / Swift↔ObjC bridges | spans above | **Yes** (legacy bridge, TurboModules, Fabric/Paper, native→JS events, Expo Modules, Swift↔ObjC) | **No** (no cross-file or cross-language resolution) |
| Shell / Bash (`.sh`) | 22 | **No** | **Built-in** (`1` error node in `scripts/free-ram/macos-simulators.sh` on `master`; keep ShellCheck for built-ins) |
| PowerShell (`.ps1`) | 6 | **No** | **No** (use PSScriptAnalyzer) |
| Mini Program markup (`.wxml`, `.wxss`; 0 `.wxs`) | 4 | **No** | **No built-in extension mapping** (`Html`/`Css` exist; `languageGlobs` remapping not tested here) |
| Config / data (`.json`, `.json5`, `.yaml`, `.yml`) | 51 | **Not indexed as code symbols** (`oh-package.json5` read for ArkTS module resolution) | **Built-in** for `.json`, `.yaml`, `.yml` (not `.json5`) |

### 4. CI and CLI integration

| Aspect | CodeGraph | ast-grep (`sg`) |
| :-- | :-- | :-- |
| Execution model | Requires pre-built local index (`codegraph init` / `codegraph index`), updated by watcher or `codegraph sync` | Stateless: parses target files on each run, zero DB or daemon |
| CI gate usage | `codegraph cycles` exits `1` when cycles exist; `codegraph affected` feeds test runners; `--json` supported; no SARIF or GitHub annotation formatter documented | `ast-grep scan` exits non-zero on `severity: error`; `--format github`, `--format sarif` (SARIF 2.1.0), `--json`; `ast-grep test` verifies samples (`Tests/check-lint.sh` in PR #104) |
| Speed / footprint | Rust parser + incremental sync (<1 s on save per README); stores `.codegraph/codegraph.db` + WAL (local disk advised; network shares can block) | Measured here: **0.02 s** (3 rules, whole tree), **54 MB** single binary, no persistent state |
| Repo config footprint | Optional `codegraph.json`; **note:** `codegraph install` writes a marker-fenced section into `AGENTS.md`/`CLAUDE.md` and adds auto-allow permissions unless skipped | `lint/sgconfig.yml`, `lint/rules/*.yml`, `lint/tests/*-test.yml` (all committed, reviewable YAML) |

### 5. Architecture

- **CodeGraph:** local-first **indexed graph database**. A compiled Rust tree-sitter kernel (README: 20 languages; `main` `e0a0db7` `langs.rs` additionally registers grammars including `arkts` and `objc`) plus portable fallback extracts symbols and edges into SQLite (`.codegraph/codegraph.db`) with FTS5 search, runs cross-file and framework/bridge resolvers, and keeps it fresh via native OS watchers and a shared background daemon. Ships with a bundled Node runtime (or npm library on Node 22.5+).
- **ast-grep + `ast-grep-mcp`:** **on-demand AST matcher and rewriter**. The Rust CLI (`0.51.4`, 29 built-in languages in `registry.rs` under default `builtin-parser`) parses files per invocation with tree-sitter, evaluates structural YAML rules/rewrites, and outputs diagnostics, diffs, JSON, or SARIF. `ast-grep-mcp` is a thin, experimental Python MCP wrapper (`requires-python >=3.13`, `uv`/`uvx`) that shells out to the `ast-grep` binary.

### 6. Maturity, license, and maintenance (GitHub API, 2026-12-26)

| Repo | Created | License | Stars / forks | Open issues | Latest release | Last push | Notes |
| :-- | :-- | :-- | --: | --: | :-- | :-- | :-- |
| [`colbymchenry/codegraph`](https://github.com/colbymchenry/codegraph) | 2026-01-18 | MIT | 81,133 / 5,416 | 420 | [`v1.6.7`](https://github.com/colbymchenry/codegraph/releases/tag/v1.6.7) (2026-11-30; 38 releases) | 2026-12-25 (`main` 114 commits ahead of `v1.6.7`) | Fast-moving (~11 months old); npm provenance + SLSA v1.0 L2; anonymous telemetry on by default during interactive setup |
| [`ast-grep/ast-grep`](https://github.com/ast-grep/ast-grep) | 2022-07-01 | MIT | 17,209 / 561 | 57 | [`0.51.4`](https://github.com/ast-grep/ast-grep/releases/tag/0.51.4) (2026-12-12; 100+ releases) | 2026-12-25 | Mature (~4.5 years old), frequent stable releases, pinned in PR #104, no telemetry documented |
| [`ast-grep/ast-grep-mcp`](https://github.com/ast-grep/ast-grep-mcp) | 2025-03-31 | MIT | 511 / 30 | 14 | **None** (0 releases; pin commit `db0ab09`) | 2026-12-23 | Explicitly marked experimental; requires `uv` and Python `>=3.13` |

### 7. Recommendation: both together vs choosing one per task

Do **not** choose one to replace the other — they occupy different layers. Keep **ast-grep mandatory in CI** for custom bug-pattern rules, treat **CodeGraph as an optional companion** for agent exploration and import-graph checks, and keep **`ast-grep-mcp` optional** for interactive rule authoring:

| Task | Use | Why |
| :-- | :-- | :-- |
| Enforce custom single-file bug-pattern rules in CI (Swift, Kotlin, JS/TS, Bash, and candidate Dart rules) | **ast-grep** only | Stateless, 0.02 s, `severity: error`, `valid`/`invalid` tests, suppressions, GitHub annotations |
| Bulk AST codemod / safe structural rewrite | **ast-grep** only | Built-in `fix`/`transform`/`rewriter` and `--interactive` |
| Agent exploration, "how does X reach Y?", refactoring blast radius across Swift↔ObjC, RN, Expo, Dart, ArkTS | **CodeGraph** only | Single-call cross-file/cross-language graph; cuts discovery calls (watch window occupancy in long sessions) |
| CI circular-import gate or diff-based test selection | **CodeGraph** (`cycles` / `affected`) | ast-grep has no cross-file import graph (not set up here yet) |
| Turn a newly fixed bug into a tested lint rule with an AI agent | **Both** | CodeGraph finds callers/bridges and regression scope; `ast-grep-mcp` (or `ast-grep` CLI) inspects ASTs, tests YAML rules, and scans history |
| PowerShell, `.wxml`/`.wxss`, or type-aware bugs | **Neither** (use platform linters) | PSScriptAnalyzer, Mini Program tooling, detekt/Android Lint, `typescript-eslint`, Dart analyzer |

## One rule set, or one linter per platform?

### What the code is

Files outside `docs/` on this branch before `master` was merged into it (2026-12-26): 46 TypeScript (+1 `.tsx`), 31 Swift, 27 Kotlin (+9 `.kts`), 23 JavaScript (+6 `.mjs`), 22 shell, 15 Dart, 6 PowerShell, 4 ArkTS (`.ets`), 4 `.m`, 4 `.h`, 2 `.wxml`, 2 `.wxss`, 31 `.json`, 12 `.json5`, 4 `.yaml`, 4 `.yml`. The Objective-C files are tests, consumer checks and one bridging header, not library code.

**Parse coverage of ast-grep 0.51.4** (run here, files with syntax error nodes on `master`): `HarmonyOS/entry/src/main/ets/pages/Index.ets` has 14 (the ArkUI `struct` syntax, parsed as TypeScript), `Tests/LifecycleTests/main.swift` 13, `scripts/free-ram/macos-simulators.sh` 1; the other Swift, Kotlin, TypeScript, JavaScript and Bash files have none. A rule can miss code inside an error node.

### Comparison

| Question | One engine for our rules (ast-grep) | One linter per platform for our rules |
| :-- | :-- | :-- |
| Rules to write for a mistake on two platforms | Two | Two |
| Languages to write rules in | YAML patterns | YAML regex, Kotlin, Dart, JavaScript, PowerShell |
| Test of a rule | `ast-grep test` for all | A different harness each; none documented for SwiftLint regex rules |
| Findings on the three measured rules | Baseline | The same |
| Run time (measured) | 0.02 s for 3 rules | 0.09 s SwiftLint; 5.35 s detekt, for fewer rules |
| PowerShell, Objective-C | **Cannot** | Can |
| Dart (`.dart`) | Built-in in `0.51.4` source (omitted from docs; not tested here) | Can |
| Type information | **No** | Yes in some (detekt, typescript-eslint, Android Lint, Dart analyzer) |
| Built-in checks | None shipped with pull request 104 | Many |

### Per platform: how a custom rule is made

| Platform, tool, licence | Write | Test | In CI | Run here? |
| :-- | :-- | :-- | :-- | :-- |
| iOS Swift: SwiftLint, [MIT](https://github.com/realm/SwiftLint/blob/0.65.1/LICENSE) | [Regex in `.swiftlint.yml`](https://github.com/realm/SwiftLint/blob/0.65.1/README.md#defining-custom-rules), or a Swift rule that needs SwiftLint built with Bazel | Swift rules can be unit tested; I found no test harness for regex rules | It [uses SourceKit](https://github.com/realm/SwiftLint/blob/0.65.1/README.md): macOS with Xcode (tried), or Linux with the SourceKit library (not tried) | **Yes** |
| iOS Objective-C: clang-tidy, [Apache-2.0 with LLVM exception](https://llvm.org/LICENSE.txt) | [Query-based custom checks](https://clang.llvm.org/extra/clang-tidy/QueryBasedCustomChecks.html) (marked experimental), or a C++ check | [`check_clang_tidy.py`](https://clang.llvm.org/extra/clang-tidy/Contributing.html) for C++ checks | Needs compile flags; runner and time not verified | No. Little reason: no Objective-C in the library |
| Android: detekt, [Apache-2.0](https://github.com/detekt/detekt/blob/v1.23.8/LICENSE) | [Kotlin rule set JAR](https://github.com/detekt/detekt/blob/v1.23.8/website/docs/introduction/extensions.md) | [`detekt-test` with JUnit](https://github.com/detekt/detekt/blob/v1.23.8/website/docs/introduction/extensions.md) | Existing `android` job; compile the JAR. [Type resolution](https://github.com/detekt/detekt/blob/v1.23.8/website/docs/gettingstarted/type-resolution.md) needs the compile classpath and is marked experimental | **Yes**, without type resolution |
| Android: Android Lint, [samples Apache-2.0](https://github.com/googlesamples/android-custom-lint-rules) | [Detector in a JAR](https://github.com/googlesamples/android-custom-lint-rules); the API is not final | [`lint-tests`](https://googlesamples.github.io/android-custom-lint-rules/api-guide/unit-testing.md.html) | Gradle, or the standalone tool, with the Android SDK ([lint](https://developer.android.com/studio/write/lint)). `Android/core` is a plain Kotlin/JVM module, so lint must be set up for it too (how: not verified) | No |
| Android: ktlint, [MIT](https://github.com/ktlint/ktlint/blob/master/LICENSE) | [Rule set JAR](https://github.com/ktlint/ktlint/blob/master/documentation/snapshot/docs/api/custom-rule-set.md) | Kotlin tests | JDK; it is built around style, so I would not put bug rules in it | No |
| Flutter/Dart: analyzer plugin, [BSD-3-Clause SDK](https://github.com/dart-lang/sdk/blob/main/LICENSE) | [A Dart package](https://dart.dev/tools/analyzer-plugins), Dart 3.10 or later | [`analyzer_testing`](https://github.com/dart-lang/sdk/blob/main/pkg/analysis_server_plugin/doc/testing_rules.md) | Runs inside `flutter analyze`, which the `flutter` job already runs | No |
| React Native and Mini Program: ESLint, [MIT](https://github.com/eslint/eslint/blob/v10.17.0/LICENSE) | [`no-restricted-syntax` selector](https://eslint.org/docs/latest/extend/selectors) or [a plugin](https://eslint.org/docs/latest/extend/custom-rules) | [`RuleTester`](https://eslint.org/docs/latest/extend/custom-rules) | `node-suites` job plus the npm packages. [Typed rules](https://typescript-eslint.io/getting-started/typed-linting) (typescript-eslint, MIT) build the TypeScript project first. `.wxml` files are not covered | No |
| HarmonyOS: DevEco Code Linter (`codelinter`), proprietary | Configures built-in rules in `code-linter.json5`. Own rules: a [secondary article](https://ost.51cto.com/posts/29500) says they are not supported (**not verified**) | none found | [Command line tool](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-command-line-codelinter) (both pages known only from a search summary; runner and time **not verified**) | No |
| Shell: ShellCheck, [GPL-3.0](https://github.com/koalaman/shellcheck/blob/v0.12.0/LICENSE) | No option to load an own rule in the [manual](https://github.com/koalaman/shellcheck/blob/v0.12.0/shellcheck.1.md); it has optional built-in checks. Own rules: ast-grep (Bash) | n/a | ubuntu `shellcheck` job | Built-ins only |
| PowerShell: PSScriptAnalyzer, [MIT](https://github.com/PowerShell/PSScriptAnalyzer/blob/main/LICENSE) | [A rule function in a module](https://learn.microsoft.com/en-us/powershell/utility-modules/psscriptanalyzer/create-custom-rule), `-CustomizedRulePath` | The guide names no harness: run it on sample files | Any runner with `pwsh` | No |

Do not start with `custom_lint` for Dart: its [repository](https://github.com/invertase/dart_custom_lint) is archived.

detekt 1.23.8 (still the latest stable release on 2026-12-26; `v2.0.0-alpha.8` is a prerelease) is built for Kotlin 2.0.21 ([compatibility](https://detekt.dev/docs/introduction/compatibility)); this repository uses 2.4.0. It parsed the Kotlin sources here; type resolution across that gap was not tried.

Other engines: [Semgrep](https://docs.semgrep.dev/supported-languages) lists Dart and Bash below full maturity; ast-grep can load [another grammar](https://ast-grep.github.io/advanced/custom-language.html) as a compiled library. Neither was tried.

**SonarCloud and Gitar, the same for every row.** Some of these tools have named importers (SwiftLint, detekt, ktlint, Android Lint, ESLint), but an importer only works under CI-based analysis, which this project does not use. Gitar cannot run any of them on a public repository; it can read and explain a failed CI log.

### Do types matter here?

- A keyword search of the fix commits since 2026-11-20 showed no bug that I can say needed type information. This was not a review of each commit.
- Two near cases: `dfade3f`, a type error that `tsc` found; and `7885094`, an empty `catch` in a PowerShell script that SonarCloud reported. PSScriptAnalyzer has a [built-in rule](https://learn.microsoft.com/en-us/powershell/utility-modules/psscriptanalyzer/rules/avoidusingemptycatchblock) for empty catch blocks (not run on the old code).
- Where types would help: the lock rule recognises block collections **by their names**. A type-aware rule could ask what the collection holds. In Swift that means a rule built into SwiftLint or another analyzer; not tried.

### Recommendation

**A mix: one engine for our own pattern rules, the platform's linter for everything it already knows.**

1. The merged ast-grep rules need no change for this recommendation: one command and one test format for Swift, Kotlin and (later) TypeScript, JavaScript and Bash. Their suppressed findings stay open (see above).
2. Then add built-in checks, one pull request each, in this order: **ESLint** for React Native and Mini Program; **detekt or Android Lint**; **PSScriptAnalyzer** (small, and the only way to reach PowerShell); **SwiftLint**. `flutter analyze` already runs. Turning on defaults can produce many warnings (version 2, not reviewed), so start with few rules.
3. Write a native custom rule only when a real bug is in Dart or PowerShell code, or needs a type. For ArkUI pages use the HarmonyOS linter's built-in rules, otherwise a test.
4. HarmonyOS: check what `codelinter` can do on the owner's machine before planning anything.

**Why this order.** Of 114 fix commits since 2026-11-20 (up to `5d00991`, `.md` files ignored, a commit can touch several folders): the iOS library 31, `ReactNative` 22, `Android` 22, `HarmonyOS` 18, `scripts` 16, `Flutter` 16, `MiniProgram` 16 (also `Tests` 36). ESLint covers two of the busy folders at once. SwiftLint comes last although the iOS library has the most fixes, because its two known bug patterns already have ast-grep rules and it needs a runner with SourceKit. The counts show where bugs were, not that a linter would have caught them.

Where this differs from the lean to "a dedicated lint rule per platform": **agreed** that rules are per platform and that each platform should run its own linter; **not agreed** that our own rules should move there. The measured rules did not improve, and they gained a build step, a slower run and a second test system.

**The strongest case for the other answer.** Both `WeakHashMap` rules match only a written `Any`, although the bug is about the key's type. A type-resolved detekt or Android Lint rule could also catch a key type that is inferred or hidden behind an alias (not tried). If such a bug appears, write that rule in the native tool.

### What would change in the merged rules

Taking the recommendation: **nothing has to change.** The additions above are later pull requests. One optional step: name the unsupported languages in `lint/README.md`.

Moving the three rules to native linters instead would mean:

- A `.swiftlint.yml` and a detekt rule module with `detekt-test`, in place of `lint/rules/`.
- Rewriting the six `ast-grep-ignore` comments to `// swiftlint:disable:next take_unretained_value` (run here: it silences the custom rule on the next line).
- A SwiftLint step on a runner with SourceKit, and a detekt step in the `android` job.
- New download pins with checksums. detekt 1.23.8 publishes no checksum on its release, so the pin would be a value computed by us.
- Keeping ShellCheck and `Tests/check-install-versions.sh` as they are.

## Let an agent write and test rules

From the ast-grep page on [prompting](https://ast-grep.github.io/advanced/prompting). Nothing here was installed or configured; no agent file of this repository was changed.

| Way | What it is | How |
| :-- | :-- | :-- |
| Full documentation as context | [`llms.txt`](https://ast-grep.github.io/llms.txt) (index) and [`llms-full.txt`](https://ast-grep.github.io/llms-full.txt) (everything, about 860 KB) | Give the agent the link |
| A standing instruction | A paragraph in `AGENTS.md` | An example of my own, not from that page: "Rules live in `lint/`. Before adding one, show the syntax tree of the bad sample, write `valid` and `invalid` samples, and run `ast-grep test`." |
| Claude Code skill | [ast-grep/agent-skill](https://github.com/ast-grep/agent-skill); GitHub reports no licence for it | `/plugin marketplace add ast-grep/agent-skill`, then `/plugin install ast-grep`; name ast-grep in the request |
| MCP server | [ast-grep-mcp](https://github.com/ast-grep/ast-grep-mcp), experimental, MIT, no releases | See below |

### Pairing CodeGraph with `ast-grep-mcp`

CodeGraph and `ast-grep-mcp` solve different halves of the agent workflow:

| Step | Tool | Why |
| :-- | :-- | :-- |
| 1. Locate the bug's callers, callees, and cross-language bridge hops (`Swift ↔ ObjC`, RN, ArkTS) | **CodeGraph** (`codegraph_explore` / `codegraph impact`) | One call returns verbatim source, call paths, and blast radius without crawling files |
| 2. Inspect AST shape, test candidate pattern rules, and scan history | **ast-grep-mcp** (below) | CodeGraph cannot match custom bug-pattern YAML rules or run `ast-grep test` |

### `ast-grep-mcp`: install and configure

Needs `ast-grep`, [`uv`](https://docs.astral.sh/uv/) and an MCP client. **None of this was run.**

The install and configuration in the [server's README](https://github.com/ast-grep/ast-grep-mcp):

```bash
git clone https://github.com/ast-grep/ast-grep-mcp.git
cd ast-grep-mcp
uv sync
```

```json
{
  "mcpServers": {
    "ast-grep": {
      "command": "uv",
      "args": ["--directory", "/absolute/path/to/ast-grep-mcp", "run", "main.py"],
      "env": {}
    }
  }
}
```

Adapted to this repository: a project file `.mcp.json` for [Claude Code](https://code.claude.com/docs/en/mcp) that runs a pinned commit without a clone:

```json
{
  "mcpServers": {
    "ast-grep": {
      "command": "uvx",
      "args": ["--from", "git+https://github.com/ast-grep/ast-grep-mcp@db0ab0969b4f7e69f6a6fc4362313008a5811db1", "ast-grep-server"],
      "env": {
        "AST_GREP_PATH": "<path printed by: bash Tests/lint-tool.sh ast-grep>",
        "AST_GREP_CONFIG": "<repository>/lint/sgconfig.yml"
      }
    }
  }
}
```

`AST_GREP_PATH` matters here because `Tests/lint-tool.sh` keeps the pinned binary in a cache folder, not on `PATH`. The commit is pinned because the project has no release; read the code before trusting it with your files.

### The loop: from a bug to a tested rule

| Step | MCP tool | Without MCP |
| :-- | :-- | :-- |
| 1. Take the bad sample from the code before the fix, the good one from the fix | | |
| 2. Look at the syntax tree | `dump_syntax_tree` | `ast-grep run -p 'lock.lock()' -l swift --debug-query=ast` (run here) |
| 3. Try the rule on the samples; combine small sub-rules until it matches only the bad one | `test_match_code_rule` | `ast-grep scan --inline-rules '<yaml>' --stdin` (run here) |
| 4. Search the sources before the fix and after it | `find_code_by_rule` | `ast-grep scan -c lint/sgconfig.yml --filter <id> .` |
| 5. Save the rule and both samples in `lint/`, then run `bash Tests/check-lint.sh` | | |

The agent proposes; step 4 on the real history and a human reading each finding decide.

## How much of the bug history can become rules

Carried over from version 2, one reader's judgement, **not re-checked**: of 113 fix commits since 2026-11-20, 15 (13%) could be single-file rules, 13 (12%) consistency scripts, 64 (57%) only tests, and 21 other (documents, examples, outside services). Read the share a rule can cover as roughly a quarter. A non-merge count run on 2026-12-26 gives 113 commits up to `5d00991` whose subject starts with `fix`, so the base matches.

## Not verified

- The Gitar plan of this account.
- Whether the OSS plan really includes editing custom profiles.
- Whether a Free organization can switch between the built-in profiles.
- Architecture rules and the security engine configuration: whether they work on Free and under Automatic Analysis.
- All SonarCloud click steps: they are copied from the documentation and were not performed.
- Whether an existing Free organization can move to the OSS plan, and whether this one is eligible.
- How the coverage condition behaves under CI-based analysis without coverage reports.
- Whether `.gitar/review/` works without a paid plan.
- The SARIF effect on the quality gate, and the gate without coverage reports.
- The example Gitar files.
- The share of false positives of the rules in daily work.
- The classification of the fix commits.
- Whether `.sonarcloud.properties` accepts wildcards, and whether Automatic Analysis applies Ignore Issues settings.
- How `check-lint.sh` behaves on an exFAT volume.
- Every row marked "No" in the per-platform table; a Linux run of SwiftLint; detekt with type resolution.
- Whether `codelinter` accepts own rules, and what it needs in CI.
- The `ast-grep-mcp` server, the Claude Code skill and the `.mcp.json` above: none was run.
- **CodeGraph:** not installed or run on this repository; token savings, cost, and residual context occupancy on this repo (198 counted `.swift`/`.m`/`.h`/`.kt`/`.kts`/`.dart`/`.ets`/`.ts`/`.tsx`/`.js`/`.mjs`/`.sh`/`.ps1` source files outside `docs/`) are not measured.
- **ast-grep:** `Dart` support compiled in `0.51.4` default `builtin-parser` (omitted from the docs table) was not tested on this repository's `.dart` files; `languageGlobs` remapping for `.wxml`/`.wxss` was not tested; no agent token/cost benchmark exists for `ast-grep` or `ast-grep-mcp`.
- **CodeGraph:** `codegraph cycles`, `codegraph affected`, and `codegraph ui` (gated behind `CODEGRAPH_UI=1`) were not run here, and SQLite WAL behavior on external/exFAT volumes was not tested.
- **CodeGraph:** the hosted PR review platform (`getcodegraph.com`, waitlist/early beta) availability and pricing.
