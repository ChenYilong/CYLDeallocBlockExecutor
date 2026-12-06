---
name: cyl-resources
description: "How resource images (app icons and other shared images) of CYLDeallocBlockExecutor stay identical on every platform: the iOS images are the source, every port uses the same pictures, and shared images go into the core resource bundle where one exists. Use before adding or changing any image or icon, adding a platform port or example, or when two platforms show different pictures."
---

# Resource images: one source, every platform (added 2026-11-30)

The rule is the `resources` section of `AGENTS.md`. When they disagree, `AGENTS.md` wins; fix this file.

## Source of truth

- App icon: `Example/Assets.xcassets/AppIcon.appiconset` (the iOS Example). Its largest file is `Icon-60@3x.png`, 180×180.
- Any other shared image: the iOS copy.

## Where the ports are

This repository has no `CrossPlatform/` folder. The ports are the top-level folders `Android`, `Flutter`, `ReactNative`, `HarmonyOS` and `MiniProgram`.

## Core resource bundle

- When a core library has a resource bundle, put the shared image there and let the examples use it.
- The core libraries use no images and ship no resource bundle (checked 2026-11-30), so the bundle step is **not applicable**. Do not add a bundle, or any image to a published package, without the owner's approval: every user of the library would receive it.

## App icon targets

| Platform | Files |
| :-- | :-- |
| Android example | `Android/example/src/main/res/mipmap-*/cyl_ic_launcher.png`, declared by `android:icon` |
| Flutter example | `Flutter/example/android/app/src/main/res/mipmap-*/ic_launcher.png`; `Flutter/example/ios/Runner/Assets.xcassets/AppIcon.appiconset` |
| React Native example | `ReactNative/example/android/app/src/main/res/mipmap-*/ic_launcher.png` and `ic_launcher_round.png`; `ReactNative/example/ios/CylDeallocExample/Images.xcassets/AppIcon.appiconset` |
| HarmonyOS | `HarmonyOS/AppScope/resources/base/media/app_icon.png`; `HarmonyOS/entry/src/main/resources/base/media/icon.png` |
| Mini Program | not applicable: the app icon is set on the WeChat platform, not in the code package |

`.examples/CYLTabBarControllerTestDemo` is an iOS-only demo and is outside this rule.

## Launch picture targets (added 2026-11-30)

The picture is `Example/Assets.xcassets/LaunchPicture.imageset` (750×1334 and 1242×2208). The Flutter and React Native iOS examples hold the same two files in their own `LaunchPicture.imageset`, and the three `LaunchScreen.storyboard` files use the same layout: fill the screen, keep the aspect ratio, align right. The Android examples (library, Flutter, React Native) and the HarmonyOS entry use the same picture (updated 2026-12-01). Below Android 12 the launch window shows it in a 540×960dp box, right-aligned and centred vertically. Android 12+ allows only an icon on one colour in the system splash, so those examples show the whole picture small and centred on `#FDC46A`. `cyl_splash_icon.xml` declares it as 50×89dp; the system enlarges it, to about 89×158dp on an API 37 emulator, and the whole picture stays inside the circular mask (a 78×139dp declaration was clipped). The layout for versions below Android 12 has not been seen on a device or emulator. HarmonyOS uses the picture as `startWindowIcon` on the same colour.

## Checklist

1. Change the iOS source first.
2. Where the source has a file of the needed pixel size, copy it byte for byte. Otherwise scale from the largest source file with a high-quality filter.
3. Keep each target's file name and pixel size. Android resources of `Android/example` keep the `cyl_` prefix.
4. Android round icons get a circular mask. iOS icons must be opaque.
5. The source is 180×180, so a 1024×1024 slot is an upscale and looks soft. Ask the owner for a larger original before a store release.
6. Verify: every PNG decodes at its expected size, view some of them, and build at least one example for each platform you changed. Say which platforms were not built.
