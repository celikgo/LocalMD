// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LocalMD",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "LocalMD", targets: ["LocalMDApp"]),
        .library(name: "LocalMDCore", targets: ["LocalMDCore"])
    ],
    targets: [
        .target(name: "LocalMDCore"),
        .executableTarget(name: "LocalMDApp", dependencies: ["LocalMDCore"], resources: [.copy("Resources/Renderer"), .copy("Resources/Welcome.md")]),
        .testTarget(name: "LocalMDCoreTests", dependencies: ["LocalMDCore"]),
        .testTarget(name: "LocalMDAppTests", dependencies: ["LocalMDApp"])
    ]
)
