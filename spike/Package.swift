// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AuraCursorSpike",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "aura-spike", targets: ["AuraSpike"]),
        .library(name: "AuraCursorCore", targets: ["AuraCursorCore"])
    ],
    targets: [
        .target(
            name: "AuraCursorCore",
            path: "Sources/AuraCursorCore",
            linkerSettings: [
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ImageIO")
            ]
        ),
        .executableTarget(
            name: "AuraSpike",
            dependencies: ["AuraCursorCore"],
            path: "Sources/AuraSpike",
            linkerSettings: [
                .linkedFramework("ApplicationServices"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ImageIO")
            ]
        ),
        .testTarget(
            name: "AuraCursorCoreTests",
            dependencies: ["AuraCursorCore"],
            path: "Tests/AuraCursorCoreTests",
            linkerSettings: [
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ImageIO")
            ]
        )
    ]
)
