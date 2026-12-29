// swift-tools-version:5.9
// A trimmed copy of CYLWebViewController for the iOS Example only; see VENDORED.md.
import PackageDescription

let package = Package(
    name: "CYLWebViewController",
    platforms: [.iOS(.v15)],
    products: [.library(name: "CYLWebViewController", targets: ["CYLWebViewController"])],
    targets: [
        .target(
            name: "CYLWebViewController",
            path: "Sources/CYLWebViewController",
            resources: [.copy("Resources/CYLJSBridgeAJAXHook.js")]
        )
    ]
)
