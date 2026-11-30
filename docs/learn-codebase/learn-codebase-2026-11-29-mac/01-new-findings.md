> **Not reviewed.** AI-generated notes on commit `f935876`; the maintainer has not checked them. Of the findings, only what is marked reproduced / `[probe]` was reproduced by running code; `[read]`, `[doc]` and `[unverified]` statements were not run.

> **Update 2026-11-30 (parts are outdated).** Commits of PR #35, now in the same branch as these notes, changed code after the commit described here. By that PR's task-log entries in `docs/Lifecycle-Callbacks.md`: **fixed:** F2 (Android, Flutter, React Native, HarmonyOS, Mini Program; iOS parity still open), F4, F5, F6, F9, F10. **Documentation or comments only:** F1, F3, F7, F11 (behavior unchanged), F12, F15, F16, part of F13. **Left open by that PR:** F8, F14, F17. This list comes from the task log; the findings were not re-run.

# New findings
Line numbers are at `f935876`. Nothing here has been fixed. The two Flutter findings ran as widget tests, not on a device.

## M1. Flutter: under MaterialApp, viewDidAppear fires after the first frame of a push
**Reproduced** [probe] with `probes/flutter_appear_probe_test.dart`.
- Documented: `viewDidAppear` follows "the route animation reaching its end" (doc comment of `CYLLifecycleMixin`, `Flutter/lib/src/lifecycle_mixin.dart`).
- Observed: pushing a route with a 300 ms transition, `viewDidAppear` and `didEnterScreen` had fired after the first frame, while the animation value read 0.00; at 0.17 nothing else had changed.
- Cause, observed in the probe: when the page subscribes to the route observer (`didChangeDependencies`), the route is `offstage` and `route.animation.status` is `completed`. `_await` sees the target status already reached and fires on the next frame.
- Why offstage [read, framework behaviour]: `MaterialApp` installs a `HeroController`, which holds a new route offstage for its first frame; an offstage route reports a completed animation.
- With a plain `Navigator` (no hero controller) the status at subscribe time was `forward`, and `viewDidAppear` waited for the end of the animation.
- `CupertinoApp` was not tried.
- Tests [read]: no test in `Flutter/test/mixin_test.dart` checks when `viewDidAppear` fires during a page's own push; its one mid-transition check covers a page returning after a pop. This explains why the suite passes.
- Effect: work that should wait for the transition to end starts at its beginning.
- Idea, not tried: take the status after the first frame, or listen on the route animation without trusting the offstage value.

## M2. Flutter: a pop before the push ends sends viewDidAppear after viewDidDisappear
**Reproduced** [probe], same file, plain `Navigator`, 300 ms transitions, pop at 50 ms.
- Observed: `viewWillAppear`, pop, `viewWillDisappear`, `viewDidDisappear`, **`viewDidAppear`, `didEnterScreen`, `viewWillDisappear`, `viewDidDisappear`, `didLeaveScreen`**.
- Cause [read]: `_willDisappear` does not clear `_appearPending`. `dispose` calls `_flushPending`, which sends the pending appear; then `_onScreen` is true, so the disappear pair is sent again.
- Control: a pop at 1000 ms gave one clean appear sequence and one clean disappear sequence.
- Under `MaterialApp` the same order did not occur, because of M1.
- Related: F5 is a pending-appear problem on Android. The React Native controller resets its appear state in `willDisappear` [read].
- Fixing M1 alone would expose this order under `MaterialApp` too [read, inference]. Fix both together.

## M3. Android: scripts/gradle.sh does not build the project on this Mac
**Reproduced.**
- `Android/scripts/gradle.sh` selects the cached Gradle 9.9.2. The project uses Android Gradle plugin 8.13.0, which failed to apply: it relies on a Gradle internal API removed in 9.6.0.
- The wrapper pins Gradle 8.14.3. With the JDK that the script selects (Android Studio's, 25.0.4 here), 8.14.3 failed too.
- JDK 17 with Gradle 8.14.3 passed all tests.
- The JDK part depends on the installed Android Studio version.

## Older items reproduced on iOS
Both with `probes/ios-center-probe.swift`, added to a temporary copy of the test app; output was the same in both launches, Debug build.

### F8: a global observer cancelled during a dispatch still runs once
**Reproduced** [probe]. Observer A cancels observer B. First dispatch ran A and B; the second ran only A.

### Key spaces: a custom block replaces a lifecycle block with the same key
**Reproduced** [probe] on iOS. The Windows matrix already lists the different key spaces; this adds the effect. A lifecycle block and then a custom block were added with one key; only the custom block ran. `CYLCallbackModel` keeps both kinds in `lifecycleKeys`. The ports keep both blocks on add [read], so code that reuses a key behaves differently on iOS.

The ports do not keep the kinds fully apart: cancel by key and re-arm by key look at both. In the Mini Program, after the same two adds, `cancelLifecycleCallback({ key })` returned `true`, removed only the lifecycle block (the first match) and left the custom block [probe, a one-line Node call on the Mini Program]. Android, Flutter, HarmonyOS and React Native have the same cancel logic, and all five ports re-arm both kinds [read].
