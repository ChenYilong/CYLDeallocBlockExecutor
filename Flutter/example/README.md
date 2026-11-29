# Flutter device check app

A page with `CYLLifecycleMixin`, a block per `LifecycleEvent` (logged as `CYL EVENT n name`, logcat tag `flutter`),
`layoutLifecycle` and `scrollLifecycle` around a 400-row `ListView`, and `LifecycleCenter.whileUserScrolls` counting
pauses and resumes (`CYL SCROLLCOUNT`). Build and run results are in
[Cross-Platform-API.md](../../docs/Cross-Platform-API.md) (round 16 Flutter and later).

```sh
cd Flutter/example && flutter pub get && flutter run --profile
```
