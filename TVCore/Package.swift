// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TVCore",
    platforms: [.iOS(.v18), .macOS(.v14)],
    products: [.library(name: "TVCore", targets: ["TVCore"])],
    targets: [
        .target(name: "TVCore"),
        .testTarget(name: "TVCoreTests", dependencies: ["TVCore"]),
    ]
)
