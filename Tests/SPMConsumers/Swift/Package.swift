// swift-tools-version:5.9
import PackageDescription
let package = Package(
    name: "SwiftConsumer",
    platforms: [.iOS(.v15)],
    products: [.library(name: "SwiftConsumer", targets: ["SwiftConsumer"])],
    dependencies: [.package(name: "CYLDeallocBlockExecutor", path: "../../..")],
    targets: [
        .target(name: "SwiftConsumer", dependencies: [.product(name: "CYLDeallocBlockExecutor", package: "CYLDeallocBlockExecutor")]),
    ]
)
