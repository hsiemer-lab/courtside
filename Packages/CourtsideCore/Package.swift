// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CourtsideCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "CourtsideCore", targets: ["CourtsideCore"])
    ],
    targets: [
        .target(name: "CourtsideCore"),
        .testTarget(
            name: "CourtsideCoreTests",
            dependencies: ["CourtsideCore"],
            resources: [.copy("Fixtures")]
        )
    ]
)
