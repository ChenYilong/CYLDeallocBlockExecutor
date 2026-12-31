> **Not reviewed.** AI-generated notes on commit `f935876`; the maintainer has not checked them. Of the findings, only what is marked reproduced / `[probe]` was reproduced by running code; `[read]`, `[doc]` and `[unverified]` statements were not run.

# Unverified items
Nothing here was run.

## U1. HarmonyOS demo: the window may not be attached
[unverified] `HarmonyOS/entry/src/main/ets/entryability/EntryAbility.ets` stores the main window in a promise callback and loads the page without waiting for it. `pages/Index.ets` attaches the window only if it is already stored when `aboutToAppear` runs, and nothing attaches it later. If the page came first, the demo would get no window events. The recorded device run in `docs/Cross-Platform-API.md` lists the window events at launch [doc], so this did not happen there. This concerns the demo, not the library.

## U2. Android: LifecycleRegistry.of scans every registry
[read] `of` in `LifecycleRegistry.kt` removes collected owners from every bucket on each call, so the cost of one call grows with the number of registries. The effect on performance was not measured.
