# Requests to CYLTabBarController for 1.100.6 (2026-12-06)

From CYLDeallocBlockExecutor, after testing against CYLTabBarController 1.100.5. **Nothing blocks CYLDeallocBlockExecutor.** The one item below is optional.

## Tested at 1.100.5

| Check | Result |
| :-- | :-- |
| iOS Example, `CYLTabBarController-Swift` 1.100.5, clean build, Xcode 27.2 | built |
| Same app on the iOS 27.2 simulator: Liquid Glass and flat tab bar, light and dark, tab switching | works ([screenshots](https://github.com/ChenYilong/ChenYilong/blob/master/CYLDeallocBlockExecutor/docs/assets/example-tabbar-1.100.5-iphone18pro-ios27.2.png)) |
| Cold Swift package consumer, default traits | resolves CYLDeallocBlockExecutor-Swift 1.4.1 and lottie-spm 4.6.1; a `CYLTabBarController` subclass with the old capitalized keys compiles with deprecation warnings, after one fix in this repository's own code (a `setViewControllers` call without `animated:`, which fails the same way against 1.100.2) |
| Cold consumer, `traits: []`, a bar with `styleType: .flatDesign` | compiles (not run) |
| Mini Program wrapper source: vendored lifecycle library | equal to this library's `MiniProgram/` at 1.4.1 |
| Mini Program wrapper source: theme, resize, memory warning (old gap M11) | forwarded, and the `onResize` size fix is there (read, not run in DevTools) |
| Android, Flutter and React Native requirement `cyl-dealloc-block-executor-core:1.4.0` | fine as it is: the library sources did not change from 1.4.0 to 1.4.1 (git diff) |

Not tested: real devices; the CocoaPods install; Android, Flutter, React Native and HarmonyOS packages of 1.100.5 (this repository's examples do not depend on them).

## Request (optional)

1. **State and check that the flat tab bar needs no `Lottie` trait under Swift Package Manager.** The flat design sources in 1.100.5 do not reference Lottie, and a consumer with `traits: []` compiles them. Wanted: one run check of a flat bar with `traits: []` (a CI step or a recorded simulator run) and one sentence in the package documentation. Verification here: this repository then corrects its note that the flat bar needs the default trait.

## For a later release, not 1.100.6

`master` of this library has the screen-focus events (`appDidBecomeActiveOnScreen`, `didTouchOutside`), which are not in a tag yet. After this repository tags them, the vendored Mini Program copy (`controller.js`, `types.js`) and the Android and iOS requirements can move if CYLTabBarController wants those events.

## 1.100.6 (added 2026-12-06)

Released: main tag at `538de076`, mirror tag at `f72ee86`. The Example and TestDemo projects now require 1.100.6.

- The mirror differs from 1.100.5 only in `README.md`; `Package.swift` is identical (still `CYLDeallocBlockExecutor-Swift` from 1.4.0, tools 6.1, iOS 15).
- **Nothing blocks.** The optional request above (run check and one sentence for a flat bar without `Lottie`) is not addressed by this diff; it stays open and stays optional.
- The `Conflicting identity for cyldeallocblockexecutor-swift` warning is still printed (this repository's local override).
- Not tested here: installing the release assets with Carthage (this repository consumes the tab bar through Swift Package Manager).

Update 2026-12-06: the `Conflicting identity` warning above is fixed in this repository (the local override is now a folder reference). Nothing is needed from the tab bar for it.
