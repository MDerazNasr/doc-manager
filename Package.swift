// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "Marginalia",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(
            name: "Marginalia",
            targets: ["Marginalia"]
        )
    ],
    targets: [
        .executableTarget(
            name: "Marginalia",
            path: "Sources/DocManager",
            resources: [
                .process("UI/Notes/ObsidianEditorV2/Resources")
            ]
        ),
        .testTarget(
            name: "MarginaliaTests",
            dependencies: ["Marginalia"],
            path: "Tests/MarginaliaTests"
        )
    ]
)
