// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KidGuardCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "KidGuardCore", targets: ["KidGuardCore"])],
    targets: [
        .target(name: "KidGuardCore"),
        .testTarget(name: "KidGuardCoreTests", dependencies: ["KidGuardCore"])
    ]
)
