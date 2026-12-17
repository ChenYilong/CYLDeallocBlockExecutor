> **Not reviewed.** AI-generated notes on commit 9dc7539, read 2026-12-16; unverified unless marked reproduced.

# Configuration and project files

## Versions
| Item | Value | Label |
|---|---|---|
| Latest git tag, podspec s.version | 1.5.2 (tags 1.5.2, 1.5.1, 1.5.0, 1.4.1, 1.4.0) | reproduced |
| Android library default version | 1.4.0 (`Android/core/build.gradle.kts:7`, `VERSION` env overrides) | reproduced |
| Flutter, React Native, Mini Program, HarmonyOS package files | 1.4.0 in each tracked file | reproduced (grep); the publish script stages the tag version in a temporary copy, so the tracked 1.4.0 is not what is published |
| Package.swift | swift-tools-version 5.9, iOS 15 | read only |
| Android library | compileSdk 34, minSdk 21, Gradle wrapper 8.14.3 | carried over |
| Android example | compileSdk / targetSdk 35, Java 17 | carried over |
| Flutter example | AGP 9.1.0, Kotlin 2.4.0, Gradle 9.3.1, 8G heap | carried over |
| React Native example | RN 0.88.0, React 19.3.0, Node 22+, compileSdk 37, target 36, minSdk 24, NDK 27.1.12297006, Kotlin 2.2.0, Gradle 9.4.1, Hermes, new architecture | carried over |
| HarmonyOS | target 6.0.1(21), compatible 5.0.0(12), hvigor 6.0.1, phone and tablet | carried over |
| Mini Program example | appid touristappid (CYL_APPID overrides), dark mode with theme.json | carried over |
| TypeScript | strict, noEmit, erasableSyntaxOnly, bundler resolution | carried over |
| CI toolchains | Node 22 (suites), Node 24 (npm publish), Java 21 (Android job), Java 17 (Maven publish, JitPack), Flutter stable | read only (ci.yml, publish-platforms.yml) |

Correction: the earlier note "1.3.0 is the latest git tag" is outdated.

## Build and analysis configuration (new or changed)
- **jitpack.yml**: jdk openjdk17; install runs `cd Android && ./gradlew :core:publishToMavenLocal :binding:publishReleasePublicationToMavenLocal`. Only the comment changed (the "not run yet" line was removed).
- **.sonarcloud.properties** (11 lines): `sonar.exclusions` = `.agents/**`, `.example-packages/**` and five manifests without lock files (Flutter and Flutter/example pubspec.yaml, HarmonyOS, MiniProgram, ReactNative package.json); `sonar.cpd.exclusions` limits duplication measurement to ReactNative/src and tests because the HarmonyOS and Mini Program libraries are line-for-line ports. The deprecated cyl_ shims are accepted Sonar findings.
- **.claude-plugin/plugin.json and marketplace.json**: see notes-repo-rules-1.md; both parse as JSON and pass `claude plugin validate .` (reproduced).
- **Workflows parse as YAML**: ci.yml, release.yml, publish-platforms.yml (reproduced with a YAML loader).
- **Example project location**: `.examples/CYLDeallocBlockExecutor-Example.xcodeproj` and TestDemo live in a hidden folder so Carthage and `xcodebuild -list` do not resolve their packages; the ObjC consumer project is `Tests/SPMConsumers/.ObjCApp`. The committed link `.example-packages/CYLDeallocBlockExecutor-Swift` points to the repository root (instructions.md:124-127) [read only; the older note about `Example/`-style xcodeproj paths below is superseded].

## Xcode project facts (carried over from earlier notes, extracted by pattern, not re-read)
| Project | Targets | iOS deployment target |
|---|---|---|
| CYLDeallocBlockExecutor.xcodeproj | CYLDeallocBlockExecutor-Framework, CYLDeallocBlockExecutor | 15.0 |
| Flutter/example/ios/Runner.xcodeproj | RunnerTests, Runner | 15.0 |
| ReactNative/example/ios/CylDeallocExample.xcodeproj | CylDeallocExample | 15.1 |
The TestDemo and Example projects moved to `.examples/` since the earlier notes; their targets and deployment targets were not re-read. The shared scheme CYLDeallocBlockExecutor-Framework exists for Carthage.

## Manifests and host settings (carried over)
- Android binding main manifest is empty; its debug manifest declares only the Robolectric HostActivity.
- React Native Android host: singleTask activity with configChanges; release signed with the template debug key (demo only).
- Flutter iOS example now opts in to Flutter's Swift Package Manager support and CI asserts that no `ios/Podfile` appears (ci.yml:109-114); the earlier note that SwiftPM was off is outdated. React Native stays on CocoaPods.
- An xcworkspace in the library project holds an absolute path from an old checkout location (harmless) [read only, not rechecked].

## Leftovers
Tracked personal xcuserdata folders were listed in finding F13; not rechecked this run.
