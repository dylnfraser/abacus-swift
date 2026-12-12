// swift-tools-version: 5.9
import Foundation
import PackageDescription

// MARK: - Binary Frameworks
//
// Releases publish the XCFrameworks as GitHub release assets (see .github/workflows/release.yml
// and scripts/package-release.sh, which fill in the version and checksums below). A checkout that
// has built the frameworks locally (./scripts/build-xcframework.sh writes them to Frameworks/)
// uses those instead, so development and CI never download anything.
let releaseVersion = "0.0.0"
let abacusChecksum = ""
let abacusliteChecksum = ""

let packageRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().path

func frameworkTarget(name: String, framework: String, checksum: String) -> Target {
    let localPath = "Frameworks/\(framework).xcframework"
    if FileManager.default.fileExists(atPath: "\(packageRoot)/\(localPath)") || checksum.isEmpty {
        return .binaryTarget(name: name, path: localPath)
    }
    return .binaryTarget(
        name: name,
        url: "https://github.com/dylnfraser/abacus-swift/releases/download/\(releaseVersion)/\(framework).xcframework.zip",
        checksum: checksum
    )
}

// Each XCFramework is a Rust static library with its own copy of the Rust runtime, so linking both
// into one test bundle duplicates symbols such as `rust_eh_personality` (some linkers allow it,
// others don't). Set ABACUS_TEST_VARIANT to `full` or `lite` to build only that variant's tests.
let testVariant = ProcessInfo.processInfo.environment["ABACUS_TEST_VARIANT"]

func includeTests(_ variant: String) -> Bool {
    testVariant == nil || testVariant == variant
}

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
        frameworkTarget(name: "AbacusFramework", framework: "Abacus", checksum: abacusChecksum),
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

        // MARK: - Lightweight Lite Preset
        frameworkTarget(name: "AbacusLiteFramework", framework: "AbacusLite", checksum: abacusliteChecksum),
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
            path: "Sources/AbacusLite",
            // Sources/AbacusLite/*.swift are symlinks to Sources/Abacus; this flag compiles out
            // full-only APIs.
            swiftSettings: [.define("ABACUS_LITE")]
        )
    ]
        + (includeTests("full") ? [
            .testTarget(
                name: "AbacusTests",
                dependencies: [
                    "Abacus"
                ],
                path: "Tests/AbacusTests"
            )
        ] : [])
        + (includeTests("lite") ? [
            .testTarget(
                name: "AbacusLiteTests",
                dependencies: [
                    "AbacusLite"
                ],
                path: "Tests/AbacusLiteTests",
                // AuditFixTests.swift is a symlink to Tests/AbacusTests/AuditFixTests.swift.
                swiftSettings: [.define("ABACUS_LITE")]
            )
        ] : [])
)
