# CYLWebViewController, vendored for the iOS Example

- Source: <https://github.com/ChenYilong/CYLWebViewController-Swift>, tag `1.101.2`, commit `a14b6e55b0ce04c5f5da05bb1003ad7f7f5aa9ce`.
- Used by `.examples/CYLDeallocBlockExecutor-Example.xcodeproj` only. It is not part of this library.

## Why a copy and not `from: "1.101.2"`

The tag depends on CYLSearchViewController and CYLCURLNetworking by revision, so SwiftPM refuses a version requirement:
`package 'cylwebviewcontroller-swift' is required using a stable-version but 'cylwebviewcontroller-swift' depends on an unstable-version package 'cylsearchviewcontroller'`.
The Example does not take commit references. Replace this folder with a `from:` package reference once a mirror tag
depends on versions only.

## Differences from the source

- Left out: `Sources/CYLWebViewController/Browser/` (needs CYLSearchViewController and CYLTabBarController),
  `Config/CYLWebHostMapping.swift` (needs CYLCURLNetworking), `Resources/CYLJSBridgeAJAXProtocolHook.js` (not used on
  iOS), the product `CYLWebViewControllerCronet`, the tests and the documents.
- Changed: `Modules/Ajax/AjaxHook/CYLJSBridgeAjaxSessionRouter.swift` no longer sets the local proxy of
  `CYLWebHostMapping`.
- `Package.swift` is rewritten: no dependencies, iOS 15 (the source says iOS 17).
