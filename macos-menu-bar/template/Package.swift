// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "sample",
    platforms: [.macOS("14.4")],
    products: [
        .library(name: "SampleKit", targets: ["SampleKit"]),
        .executable(name: "Sample", targets: ["Sample"]),
    ],
    targets: [
        .target(name: "SampleKit"),
        .executableTarget(name: "Sample", dependencies: ["SampleKit"]),
        .testTarget(name: "SampleKitTests", dependencies: ["SampleKit"]),
    ]
)
