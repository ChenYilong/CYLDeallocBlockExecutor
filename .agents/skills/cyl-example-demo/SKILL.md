---
name: cyl-example-demo
description: "How a demo example of CYLDeallocBlockExecutor shows a table-view style with sections: replace it with CollectionViewClassifyMenu's tag list (section headers with titles, default tail fold control after 3 rows, tap = old cell action, long-press subtitle popover with an arrow, wrapping titles, adaptive width, 3 rows max). Also the `example` tag: tag list and CYLTabBar show Liquid Glass first with a switch to flat, on a gradient with moving waves: a pale mint to grey base from the reference image in light mode, a dark base from the development Mac terminal profile colors in dark mode. Use before adding or changing a grouped list, tab bar, screen background or style switch in any example."
---

# Example demo: sectioned lists (added 2026-11-25)

The same rule is in `instructions.md` ("Example demo: sectioned lists use the ClassifyMenu tag list"). When they disagree, `instructions.md` wins; fix this file.

## Checklist

0. (owner, 2026-12-09, repeated 2026-12-18) Before any example operation, read this file, the `example` section of `AGENTS.md` and the example sections of `instructions.md` in full. Then start.
1. Does the screen need sections (grouped rows)? If not, stop; this rule does not apply. Scroll-test lists of the Android, Flutter, React Native, HarmonyOS and Mini Program examples stay as they are.
2. Build one `CYLTagListView`: one tag per row (main title and icon), one section per group, a title on every section header.
3. Fold: `defaultVisibleRows = 3` (the example's maximum), the fold control shows "More" / "Less" with its built-in icon.
4. Tap: `tagClickHandler` runs the old `didSelectRowAt` action.
5. Long press: `tagLongPressHandler` shows the subtitle in a small popover with an arrow; return `.none` from `adaptivePresentationStyle(for:)` so it stays a popover on iPhone.
6. Wrap: `style.titleWraps = true`; tag width adaptive, so a row holds as many tags as fit.
7. Missing API: add it to CollectionViewClassifyMenu first (its own repository and session); never reach into tag views from the example.
8. Dependency: Example app only; one copy of this library (`:path`); never add the menu to this library's `podspec` or `Package.swift`.
9. Verify on one simulator of your own: tap, long-press popover, fold with More / Less, a wrapped title; labeled original-pixel screenshots.
10. Style: Liquid Glass. Colorful backdrop behind the list; `style.backgroundColor = .clear`; translucent tag appearances with a light 1 pt border and a large corner radius; header and fold colors readable in light and dark. Public style API only; real `UIGlassEffect` per tag is a CollectionViewClassifyMenu change first. Screenshot in light and dark. **Superseded on glass (owner, 2026-12-05):** use the library's default Liquid Glass (CollectionViewClassifyMenu): set no tag fill, border, corner radius, elevation or section color on glass, because they cover it. Custom fills and borders belong to the flat look only.

## Checklist: `example` tag (added 2026-11-30)

The full rule is in `instructions.md` ("Example tag: Liquid Glass first"). When they disagree, `instructions.md` wins.

11. Tag list: `style.backgroundStyle` and `style.sectionBackgroundStyle` are `.liquidGlass` when the switch is on, `.flat` when off. Keep the section cards translucent in both.
12. CYLTabBar: `styleType: .liquidGlass` when on, `.flatDesign` when off (needs the `CYLFlatDesignTabBar` subspec, in one `pod` line with `:subspecs`). A switch change builds a new tab bar controller.
13. The switch has the accessibility label "Liquid Glass" and is on at every launch.
14. Gradient: two colors, `#00033F` on top and `#00FFBC` at the bottom (read 2026-11-30); the top color holds down to 55 percent. Light text on it.
15. Reading the colors again (macOS only): find the profile of the running session (`ITERM_PROFILE`, or `it2 session get-var profileName`), then take "Background Color" and "Foreground Color" of that profile from the iTerm2 preferences file, converted with `plutil -convert binary1 -o -` and parsed with Python's `plistlib` (the XML output of `defaults export` did not parse). Read only the color keys. The file is outside the repository: follow the `file-scope` tag. Never commit the profile name or a local path.
16. On Windows, ask a macOS session for the two values; do not read or invent them.
17. Verify: glass in light and dark, flat after the switch, glass again after switching back, and a tag tap in flat mode still does the old action. Pod changes: if `pod install` looks for a `1.100.0` tag, check in a fresh clone; on 2026-11-30 it failed only on a checkout with an existing `Pods/`.
18. Fold control (2026-11-30, replaces "More" / "Less" in items 3 and 9): `tagList.foldControl = CYLMenuFoldControl(position: .tail)` with `defaultVisibleRows = 3`. No custom titles or content. Verify: three rows plus the chevron circle when folded, every tag when expanded, folded again after a second tap, in glass and flat.
19. Build the app with the `CYLDeallocBlockExecutor-Example` scheme (the `CYLDeallocBlockExecutor` scheme succeeds without rebuilding the app).
20. (2026-11-30, replaces item 14) Principle: light mode = light base, dark text; dark mode = dark base, light text. Dark: `#00033F` to `#005769`, waves `#00FFBC`. Light: `#FEEDD4` to `#FBD4B6`, waves `#F69448` (the two largest hue areas of the app icon, mixed 60% toward white; measure again if the icon changes).
21. No `overrideUserInterfaceStyle` on example screens. Every color over the gradient is dynamic; resolve layer colors again in `traitCollectionDidChange`.
22. Waves: slide sine-shaped layers sideways, keep the upper area still, start again in `didMoveToWindow` and on `willEnterForeground`, stay still with Reduce Motion.
23. Verify with the app running: `xcrun simctl ui <UDID> appearance light`, then `dark`, no relaunch; glass and flat in both; two screenshots a few seconds apart differ in the wave area only, also after a tab switch and after the background; with Reduce Motion they do not differ. Compute text contrast (at least 4.5:1, waves overlapped).
24. (2026-11-30, replaces the light colors of item 20) Light: `#A6FFE8` at the top leading corner to `#B8BACA` at the bottom trailing corner, diagonal; waves white at 1.2 times the dark opacity; flat tag edge faint grey. Dark is unchanged. Compare screenshot pixels with the reference after any change to the colors or waves: above the waves they should be close, and the waves must not wash out the lower part.
25. (2026-11-30, replaces "Dark is unchanged" of item 24) The dark gradient is diagonal like light, top leading to bottom trailing; dark colors are unchanged.
26. (2026-12-01) Every tab shows the gradient. A demo that repaints a background gets a small view of its own (on Log: the title capsule), never the whole screen. Table screens use the backdrop as `backgroundView` with clear cells.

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
- (owner, 2026-12-09) Mirrors, not libraries: a sibling library comes from `https://github.com/ChenYilong/<library name>-Swift.git` with a `from:` version, in examples, sync scripts and the core's sub-components. Never the library repository (CYLTabBarController issue #826: 703 MB against 2.8 MB). One URL per dependency graph. Exception: a check of an unreleased commit of this repository, with a timeout.
