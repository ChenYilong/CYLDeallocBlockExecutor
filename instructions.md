# CYLDeallocBlockExecutor folder instructions

Read this file before reading or writing files in this repository. It inherits the vault's root `instructions.md`.

> **Before you run a simulator, you must read the "Simulator rules" section below or `.agents/skills/cyl-simulator-run/SKILL.md`.**

## Where the rules are

- This file: the repository rules.
- `AGENTS.md`: tagged agent rules. Its `memory` tag applies before running claude-mem's learn-codebase.
- `.agents/skills/cyl-naming/SKILL.md`: how to name new code (the rules below, as a skill).
- `.agents/skills/cyl-example-demo/SKILL.md`: how a demo example shows sectioned lists (the "Example demo" rule below, as a skill).
- `.agents/skills/cyl-simulator-run/SKILL.md`: the checklist of the "Simulator rules" below.
- `.agents/skills/cyl-resources/SKILL.md`: how resource images stay identical on every platform (the `resources` tag of `AGENTS.md`).
- `docs/instructions/ci-cd.md`: the full `ci-cd` rule, including the documents-only rule.
- `.agents/skills/cyl-ci-wait/SKILL.md`: what to do while you wait for CI: run `Tests/run-local-ci.sh`, fix failures (the `ci-cd` tag of `AGENTS.md`).
- `.agents/skills/cyl-git/SKILL.md`: read in full before any git operation; git pulls over HTTP/1.1 (the `git` tag of `AGENTS.md`).
- `docs/learn-codebase/README.md`: how to run learn-codebase (one stable notes set, skills updated while reading, mirror and plugin).
- `.agents/skills/cyl-dealloc-block-executor-integration/SKILL.md`: the integrator skill the Claude plugin (`.claude-plugin/`) exposes; every other skill in `.agents/skills/` is for maintainers.
- `docs/Lifecycle-Callbacks.md`: the task log, the API design and the score.
- `docs/instructions/memory.md`: the full `memory` rule (owner, 2026-12-09): read the memory tag files in full before any claude-mem operation, the default check `scripts/check-claude-mem.py`, and the fix record of the non-ASCII device name. Checklist: `.agents/skills/cyl-memory/SKILL.md`.

## Working rules

- Write repository instructions, skills, docs, code comments and commit messages in English.
- Log every task in `docs/` before starting it (TODO, then DONE), with the user's prompt verbatim.
- Screenshots and other attachments go to the image repository, not to this repository: `CYLDeallocBlockExecutor/docs/assets` in <https://github.com/ChenYilong/ChenYilong> (the `assets` tag of `AGENTS.md`). Load them from `../ChenYilong/CYLDeallocBlockExecutor/docs/assets/` first, then after `git -C ../ChenYilong pull` there, then from the network. If `../ChenYilong` is missing, clone it first (`git clone git@github.com:ChenYilong/ChenYilong.git` in the parent folder). Never commit an image under `docs/` here.
- Commits: Commitizen style, English only, body line `By  @ChenYilong <luohanchenyilong@163.com>`. Never commit `._*` files.
- Tests: `bash Tests/run-lifecycle-tests.sh <simulator UDID>` (Debug) and with `CYL_TEST_CONFIGURATION=release`; `sh scripts/release.sh spm HEAD`; CI is `.github/workflows/ci.yml`.

## Naming: prefixes after the static analysis (2026-11-22)

Re-evaluated with SonarCloud's report on CYLTabBarController PR #788 (956 open issues: 743 `swift:S100`, 146 `swift:S115`, 16 `S116`, 11 `S117`, 3 `S101`). Sonar's default Swift formats: functions `^[a-z][a-zA-Z0-9]*$` (S100), constants the same (S115), classes `^[A-Z][a-zA-Z0-9]*$` (S101). `cyl_foo` fails S100; `cylFoo` and `CYLFoo` pass.

### Why the prefixes existed

- Objective-C categories: a category method with the same selector as another category's method replaces it at run time, silently. The `cyl_` prefix keeps our selectors apart.
- Objective-C has one global class namespace: two classes with the same name collide. The `CYL` prefix keeps our classes apart.

### What Swift changes, and what it does not

| Kind of name | Rule | Why |
| :-- | :-- | :-- |
| Types (class, struct, enum, protocol, typealias) | Keep `CYL` | Swift types live in their module, but `@objc` classes and every `NSObject` subclass are registered in the Objective-C runtime by name, which is still one global namespace. `CYLFoo` passes S101. A module named like one of its types (`CYLTabBarController`) breaks `Module.Type` qualification, so the prefix is the reliable way to tell types apart. |
| Members of our own types | No prefix: `event`, `invoke(for:)` | The type is the namespace. |
| Members added in extensions of types we do not own (`NSObject`, `UIViewController`, `UIView`, `UITabBarItem`) | Prefix in camelCase: `cylWillDealloc(…)`; add `@objc(cyl_willDealloc…)` when the member must stay visible to Objective-C | Two modules can add the same member to the same system type; Swift has no stable syntax to pick an extension member by module, so the call becomes ambiguous. An `@objc` extension member is a category method and can replace another one at run time, exactly as in Objective-C. camelCase passes S100; the `@objc` name keeps the Objective-C selector unchanged. |
| Global constants and functions | `cylFoo` (camelCase), or a static member of a `CYL` type | S115 / S100. A global in a module can still clash at call sites that import two modules. |
| Released names (`cyl_willDealloc(selfCallback:)`, `cyl_cancelDeallocCallback(identifier:)`, `cyl_cancelAllDeallocCallbacks()`, `CYLDeallocCallbackIllegalIdentifier`, 1.3.0) | Keep as `@available(*, deprecated, renamed:)` shims that forward to the new name | Existing callers keep compiling with a fix-it. Sonar still reports the shims; accept those few issues until a major release removes them. Unreleased names (everything new in 1.4.0) are renamed without shims. |
| Objective-C selectors and Objective-C headers | Unchanged (`cyl_`, `CYL`) | The Objective-C rules above still hold, and changing a selector breaks callers. |

### Other languages (guidance; check each platform before relying on it)

- Kotlin / Java (Android): packages namespace classes; extension functions are resolved statically and can be renamed on import (`import … as …`). No class or extension prefix is needed for collisions. Android resources (layouts, drawables, strings, styles, attributes) are merged into the app's single namespace: keep a resource prefix (`cyl_`, Gradle `resourcePrefix`).
- Dart (Flutter): libraries namespace everything, `import … as` and `hide` resolve clashes, extensions are named. No prefix needed for collisions; platform channel names and asset paths are global strings: keep a prefix there.
- ArkTS (HarmonyOS) and JavaScript / TypeScript (React Native, WeChat Mini Program): ES modules namespace code. Global names still clash: custom component tags, global CSS class names, native module names, event names, storage keys, resource names. Keep a prefix on those.

Added 2026-11-30: when the Swift signature has no Objective-C form (for example a block that takes `Unmanaged`), or Objective-C must be able to pass `nil`, `@objc` cannot go on the camelCase member. Declare a separate member with the old selector in `@objc(...)` and hide it from Swift with `@available(swift, obsoleted: 1.0)`. `Tests/LifecycleTests/CYLObjCCompatTests.m` calls every 1.3.0 selector; add a call there for each new one.

### Applied in this repository (1.4.0)

`cyl_addLifecycleCallback` → `cylAddLifecycleCallback`, and the same for every member listed in [docs/Lifecycle-Callbacks.md](docs/Lifecycle-Callbacks.md); the 1.3.0 names above stay as deprecated shims; `CYLLifecycleEvent`, `CYLLifecycleTiming`, `CYLLifecycleInfo`, `CYLDeallocCallback` keep their names.

## Example demo: sectioned lists use the ClassifyMenu tag list (2026-11-25)

Category: example demos (every example layer of this repository). This file has far fewer than 200 lines, so the rule lives here; the skill `.agents/skills/cyl-example-demo/SKILL.md` repeats it as a checklist. When they disagree, this file wins; fix the skill.

- **When:** a demo screen needs a table-view style with sections (grouped rows). Do not build a grouped table; use the tag list of CollectionViewClassifyMenu (`CYLTagListView`), one tag per row, the row's main title and icon as the tag's title and image.
- **Sections:** use the tag list's section style. Every section header has a title; an empty title is a bug.
- **Fold:** a section with more rows than the maximum shows a fold button, "More" or "Less" with the built-in icon (the tag list's fold control, `defaultVisibleRows`). In this repository's example the maximum is 3 rows.
- **Fold control (2026-11-30, replaces the "More" / "Less" words above):** the tag list uses the library's default tail control, `CYLMenuFoldControl(position: .tail)` (default content: the icon alone, a circle after the last visible tag), with `defaultVisibleRows = 3`: a section shows three rows and folds the rest.
- **Tap:** tapping a tag does exactly what tapping the old cell did (same navigation, same logs).
- **Long press:** a long press on a tag shows the row's subtitle in a small floating box with an arrow, through the tag list's long-press API (`tagLongPressHandler`). On iPhone the popover must stay a popover (`adaptivePresentationStyle` returns `.none`), not a sheet.
- **Wrapping and width:** tag titles may wrap to more lines (the style's title-wrap API, `CYLMenuStyle.titleWraps`); never a one-line limit. Tag width is adaptive, so one row holds as many tags as fit.
- **Core first:** when the tag list lacks an API, add it in CollectionViewClassifyMenu (its own repository and session); never reach into the tag's views from the example.
- **Dependency:** the Example app only (a project-level package reference); never in this library's `podspec` or `Package.swift`. CollectionViewClassifyMenu reaches this library through CYLTabBarController, so the Example must resolve exactly one copy of this library (the one in this repository, `:path`).
- **Style:** Liquid Glass (2026-11-25). The tag list of every example demo screen uses a Liquid Glass look: a colorful backdrop behind the list (glass needs something to refract), translucent tags with a thin light border and a large corner radius, a clear list background, text readable in light and dark. Use the public `CYLMenuStyle` / `CYLTagAppearance` API; true system glass (`UIGlassEffect`, iOS 26+) per tag is added to CollectionViewClassifyMenu first, then adopted here. **Superseded on glass (owner, 2026-12-05):** use the library's default Liquid Glass (CollectionViewClassifyMenu): set no tag fill, border, corner radius, elevation or section color on glass, because they cover it. Custom fills and borders belong to the flat look only.
- **Scope:** lists that exist to test scrolling (the fling rows of the Android, Flutter, React Native, HarmonyOS and Mini Program examples) stay as they are.

### Example tag: Liquid Glass first, a flat switch, a two-color gradient (2026-11-30)

Tag: `example` in `AGENTS.md`. Applies to every example layer that has a tag list or a CYLTabBar. In this repository that is the iOS Example only (2026-11-30); the other platforms' examples have neither.

- **Tag list:** Liquid Glass first, through `CYLMenuStyle.backgroundStyle = .liquidGlass` and `sectionBackgroundStyle = .liquidGlass`. This adopts the per-tag system glass that the "Style" line above waited for: the pinned CollectionViewClassifyMenu has it. Section cards stay translucent, so the gradient shows through.
- **CYLTabBar:** the liquid style first (`styleType: .liquidGlass`).
- **Switch:** the example has a labeled switch that changes both to flat (`.flat` tags, `styleType: .flatDesign`) and back. Every launch starts with glass. The tab bar style is fixed at creation, so the switch builds a new controller. `.flatDesign` needs the `CYLTabBarController/CYLFlatDesignTabBar` subspec (without it the default style is used, which iOS 26 and later draw as glass); declare it with `:subspecs` in one `pod` line.
- **Gradient:** the background of the tab bar's screens uses two colors, the main custom colors (background and foreground) of the iTerm2 profile in use by the running iTerm2 on the development Mac. Values read on 2026-11-30, sRGB: `#00033F` (top) and `#00FFBC` (bottom). Text on the gradient stays light and readable in light and dark mode. A screen whose background is itself the thing being demonstrated keeps it (the Log tab's random theme background).
- **Who reads the colors:** a macOS session. A Windows session sends the task to a macOS session through a cross-session message and uses the values it gets back.

### Example tag: light and dark backgrounds, moving waves (2026-11-30)

Tag: `example`. Replaces the "Gradient" line above, including "Text on the gradient stays light and readable in light and dark mode".

- **Principle:** light mode shows a light base with dark text, dark mode a dark base with light text. The two must be clearly different; otherwise the components cannot be tested over both. No screen of the example forces an appearance (`overrideUserInterfaceStyle`), and every text, icon, fill and border over the gradient is a dynamic color.
- **Dark:** `#00033F` (top) to `#005769` (bottom), waves `#00FFBC`. These are the terminal profile colors; the bottom is one third `#00FFBC` over `#00033F`, because the unmixed color is not a dark base.
- **Light:** the two largest color areas of the app icon (`AppIcon.appiconset`, `Icon-60@3x.png`, opaque pixels grouped by hue: pale yellow `#FDD394` 33%, orange `#F69448` 31%, gray and white 27%), each mixed 60% toward white so the base is light: `#FEEDD4` (top) to `#FBD4B6` (bottom), waves `#F69448`. Clustering the same pixels by RGB distance ranks the areas differently; the hue groups match the two sun-ray colors seen in the icon.
- **Automatic switch:** the background changes with the appearance while the app runs. Layer colors are `CGColor`, so resolve them again in `traitCollectionDidChange`.
- **Waves:** three sine-shaped layers slide sideways over the lower part; the gradient and the area behind the upper content stay still. Start them again when the view enters a window and when the app returns to the foreground. With Reduce Motion on, they stay still.
- **Contrast:** text against the background is at least 4.5:1, also where all waves overlap. Computed from the colors (not from screen pixels, and without the cards and tags on top): light 11.0:1 at the lowest, dark 4.8:1.

### Example tag: light colors from the owner's reference image (2026-11-30)

Tag: `example`. Replaces the "Light" line above (app icon colors). The principle above is unchanged.

- **Light:** `#A6FFE8` (top leading) to `#B8BACA` (bottom trailing), a diagonal linear gradient, sampled from the owner's reference image (a screenshot of light and dark example screens; it is not in this repository). The endpoints are extrapolated from the samples. The first is `#00FFBC` mixed 65% toward white; the second is close to `#00033F` mixed 72% toward white.
- **Dark:** unchanged, including its top-to-bottom direction. The reference's dark screens run diagonally between colors close to `#00033F` and `#005769`.
- **Dark direction (2026-11-30, later; replaces the line above where they differ):** diagonal like light, from the top leading to the bottom trailing corner, because the first request said the wanted result is the reference image. The colors are unchanged. Decided by the advisor for the owner.
- **Log tab (2026-12-01):** it shows the same moving gradient, behind clear cells. The "Random background" demo colors the capsule behind the Log title, not the whole screen, so both stay visible.
- **Waves in light mode:** white, 1.2 times the dark opacity. They make the lower part lighter than the reference, by about 20 color steps near the bottom corners; stronger waves washed the colors out more.
- **Flat tags in light mode:** a faint grey edge (the orange edge is gone).
- Text `#1C1C1E` contrast, computed from the endpoint colors: 14.7:1 and 8.8:1.
- "The area behind the content stays still" above holds while sections are folded; expanded rows can reach the waves.

## Simulator rules (2026-11-25)

Category: testing. Read this before every simulator run.

- After a simulator run and its test screenshots, immediately terminate the app and shut down the simulator process. Start them again when you need them. Never leave the app or the simulator running after the task is done.
- Use your own simulator, by UDID: `xcrun simctl terminate <UDID> <bundle id>`, then `xcrun simctl shutdown <UDID>`. Never `xcrun simctl shutdown all`; it stops other sessions' simulators.
- Verify with `xcrun simctl list devices | grep Booted`: none of yours may remain.
- **mobai first (owner, 2026-12-18).** When you dry-run local CI (`Tests/run-local-ci.sh`), use mobai (tool `simslim`) first: `simslim on <udid>` slims your own simulator; screenshots and app control stay with `xcrun simctl`. If it is not installed on this machine, install it and use it: `brew install mobai-app/tap/simslim`. Homebrew refuses a formula from an untrusted tap (`brew trust mobai-app/tap` once; trusting a third-party tap is the owner's decision, so ask for it when brew says so). The rules above still apply to every simulator you open with it. Without mobai (not installed and not trusted), say so in the CI report and fall back to `xcrun simctl`.

## Dependencies: SwiftPM, never CocoaPods (`example` tag, owner, 2026-12-04)

- The iOS Example and CI take dependencies through Swift Package Manager with versions (`from:`), never CocoaPods, and the README shows no CocoaPods demo. No `Podfile` for the iOS Example, no `pod install` or `pod lib lint` in CI. This replaces every earlier line about the Example's pods (`pod` lines, `:path`, subspecs, `pod install`).
- The Example project is `.examples/CYLDeallocBlockExecutor-Example.xcodeproj` (hidden folder on purpose: Carthage lists every Xcode project it finds, except those in dot folders, and `xcodebuild -list` resolves their packages; `projectDirPath` is `..`, so `$(SRCROOT)` is the repository root). TestDemo is `.examples/CYLTabBarControllerTestDemo`, the Objective-C consumer is `Tests/SPMConsumers/.ObjCApp`.
- Remote packages are declared in `CYLDeallocBlockExecutor-Example.xcodeproj` (the Example only; `CYLDeallocBlockExecutor.xcodeproj` holds the framework target for Carthage) with "up to next major" version requirements. No commit or branch references. Tab bar: `CYLTabBarController-Swift` from 1.100.6 since 2026-12-06 (1.100.5 until then; its mirror differs from 1.100.5 only in the README) (the flat tab bar needs its default trait `Lottie`) (1.100.2 until 2026-12-06; under SwiftPM a flat bar compiled with `traits: []` at 1.100.5, run not checked). Menu: `CollectionViewClassifyMenu-Swift` from 1.0.1.
- This library comes from the checkout: the committed symbolic link `.example-packages/CYLDeallocBlockExecutor-Swift` points to the repository root, so that SwiftPM replaces the tab bar's dependency on the mirror with the local code (one copy).
- Update 2026-12-06: the link is now a folder reference in the Example project (it overrides the tab bar's remote dependency), not a local package reference, which printed `Conflicting identity`. The tab bar reference names its trait (`traits = ( Lottie, );` in the project file): without it Xcode 27.2 left Lottie out of some builds and out of `Package.resolved` in some runs. Do not add a direct `lottie-spm` reference (tried: Lottie was then missing from every build).
- The library's podspec stays: publishing and consumers of CocoaPods are outside this rule.
- Owner, 2026-12-04: Flutter's iOS example opts in to Flutter's Swift Package Manager support (`enable-swift-package-manager: true`); React Native stays as it is, on CocoaPods (no SwiftPM path yet). With no native iOS plugin, Flutter adds no package to the Xcode project (checked with Flutter 3.47.9).
- CocoaPods-to-SwiftPM migration, dependency problems (owner, 2026-12-04): ask the advisor; create a new repository that supports SwiftPM only if needed, that is, when no version of the dependency supports SwiftPM. A tag or release of such a repository stays with the owner (`ask-owner`).
- The link is committed because `carthage build` and `xcodebuild -list` resolve the project's packages from a plain checkout; without it they fail.
- **Mirrors, not libraries (owner, 2026-12-09):** examples, and the sub-components the core depends on, use the source mirror `<library name>-Swift` of a sibling library, never the library repository (the owner's public repositories whose name ends in `-Swift`; on 2026-12-09: `CYLTabBarController-Swift`, `CYLDeallocBlockExecutor-Swift`, `CYLSearchViewController-Swift`, `CYLTableViewPlaceHolder-Swift`, `CollectionViewClassifyMenu-Swift`). A mirror holds `Package.swift`, the sources, LICENSE and README, and (this library's mirror, since the first release after 2026-12-16) the skills `.agents/skills/` and `.claude-plugin/`; it gets the same tags as its library. Reason: CYLTabBarController issue #826 (comment 7513145974): a SwiftPM resolve of the library repository downloaded 703 MB, the mirror 2.8 MB. One URL per dependency graph: never the library URL and its mirror together. Sync and test scripts follow the same rule; the only exception is a check of an unreleased commit of this repository (the mirror has tags only), which then needs a timeout (see `Tests/check-spm-remote-consumer.sh`).
- **Read first (owner, 2026-12-09):** before any example operation, read the `example` section of `AGENTS.md`, the skill `cyl-example-demo` and these example sections in full.
