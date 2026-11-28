// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "abacus-swift",
    platforms: [
        .macOS(.v13),
        .iOS(.v16)
    ],
    products: [
        .library(
            name: "Abacus",
            targets: ["Abacus"]
        ),
        .library(
            name: "AbacusLite",
            targets: ["AbacusLite"]
        )
    ],
    targets: [
        // MARK: - Full Engine
        .binaryTarget(
            name: "AbacusFramework",
            path: "Frameworks/Abacus.xcframework"
        ),
        .target(
            name: "AbacusFFI",
            path: "Sources/AbacusFFI",
            publicHeadersPath: "include"
        ),
        .target(
            name: "AbacusRS",
            dependencies: [
                "AbacusFFI",
                "AbacusFramework"
            ],
            path: "Sources/AbacusRS"
        ),
        .target(
            name: "Abacus",
            dependencies: [
                "AbacusRS",
                "AbacusFramework"
            ],
            path: "Sources/Abacus"
        ),
        .testTarget(
            name: "AbacusTests",
            dependencies: [
                "Abacus"
            ],
            path: "Tests/AbacusTests"
        ),

        // MARK: - Lightweight Lite Preset
        .binaryTarget(
            name: "AbacusLiteFramework",
            path: "Frameworks/AbacusLite.xcframework"
        ),
        .target(
            name: "AbacusLiteFFI",
            path: "Sources/AbacusLiteFFI",
            publicHeadersPath: "include"
        ),
        .target(
            name: "AbacusLiteRS",
            dependencies: [
                "AbacusLiteFFI",
                "AbacusLiteFramework"
            ],
            path: "Sources/AbacusLiteRS"
        ),
        .target(
            name: "AbacusLite",
            dependencies: [
                "AbacusLiteRS",
                "AbacusLiteFramework"
            ],
            path: "Sources/AbacusLite"
        ),
        .testTarget(
            name: "AbacusLiteTests",
            dependencies: [
                "AbacusLite"
            ],
            path: "Tests/AbacusLiteTests"
        )
    ]
)
