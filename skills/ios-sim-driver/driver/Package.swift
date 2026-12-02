// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "sim-driver",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "sim-driver", targets: ["sim-driver"])
    ],
    targets: [
        .target(name: "SimDriver"),
        .executableTarget(name: "sim-driver", dependencies: ["SimDriver"]),
        .testTarget(name: "SimDriverTests", dependencies: ["SimDriver"]),
    ]
)
