// swift-tools-version:5.9
import PackageDescription
let package = Package(
    name: "ObjCConsumer",
    platforms: [.iOS(.v15)],
    products: [.library(name: "ObjCConsumer", targets: ["ObjCConsumer"])],
    dependencies: [.package(name: "CYLDeallocBlockExecutor", path: "../../..")],
    targets: [
        .target(name: "ObjCConsumer", dependencies: [.product(name: "CYLDeallocBlockExecutor", package: "CYLDeallocBlockExecutor")]),
    ]
)
