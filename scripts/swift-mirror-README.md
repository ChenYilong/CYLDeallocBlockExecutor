# CYLDeallocBlockExecutor for Swift Package Manager (source mirror)

This repository is a **source mirror** of [ChenYilong/CYLDeallocBlockExecutor](https://github.com/ChenYilong/CYLDeallocBlockExecutor), made for
Swift Package Manager (SwiftPM). It holds only `Package.swift`, the library sources in `CYLDeallocBlockExecutor/` and the `LICENSE`, so adding it
to a project downloads well under a megabyte, not the whole repository. Do not edit it: every file is replaced when the mirror is synced
(`scripts/sync-swift-mirror.sh` in the source repository). Issues and pull requests belong to the source repository.

Latest sync: tag `@TAG@`, source commit `@SHA@`. Each tag here has the same files as the same tag of the source repository.

```swift
dependencies: [
    .package(url: "https://github.com/ChenYilong/CYLDeallocBlockExecutor-Swift.git", from: "@TAG@"),
],
targets: [
    .target(name: "YourApp", dependencies: [
        .product(name: "CYLDeallocBlockExecutor", package: "CYLDeallocBlockExecutor-Swift"),
    ]),
]
```

Use only one of the two URLs in a dependency graph (this mirror or the source repository), never both: SwiftPM would see two packages
with the same targets. CocoaPods, Carthage and Android keep using the source repository. iOS 15 or later is required.
