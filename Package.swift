// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "windman",
    platforms: [
        .macOS(.v14),
    ],
    products: [
        .executable(name: "windman", targets: ["windman"]),
    ],
    targets: [
        .executableTarget(
            name: "windman",
            path: "Sources/windman",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon"),
            ]
        ),
        .testTarget(
            name: "windmanTests",
            dependencies: ["windman"],
            path: "Tests/windmanTests"
        ),
    ]
)
