// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MindyCore",
    platforms: [.macOS("27.0")],
    products: [
        .library(name: "MindyCore", targets: ["MindyCore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/weichsel/ZIPFoundation.git", exact: "0.9.20"),
    ],
    targets: [
        .target(
            name: "MindyCore",
            dependencies: [.product(name: "ZIPFoundation", package: "ZIPFoundation")]
        ),
        .testTarget(
            name: "MindyCoreTests",
            dependencies: ["MindyCore", .product(name: "ZIPFoundation", package: "ZIPFoundation")],
            resources: [.copy("Fixtures")]
        ),
    ]
)
