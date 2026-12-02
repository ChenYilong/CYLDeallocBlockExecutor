// swift-tools-version:6.0
import PackageDescription
// A consumer compiled in the Swift 6 language mode (strict concurrency) that depends on this package by path.
let package = Package(
    name: "Swift6Consumer",
    platforms: [.iOS(.v15)],
    products: [.library(name: "Swift6Consumer", targets: ["Swift6Consumer"])],
    dependencies: [.package(name: "CYLDeallocBlockExecutor", path: "../../..")],
    targets: [
        .target(name: "Swift6Consumer", dependencies: [.product(name: "CYLDeallocBlockExecutor", package: "CYLDeallocBlockExecutor")]),
    ],
    swiftLanguageModes: [.v6]
)
