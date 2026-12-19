// swift-tools-version: 5.9
import Foundation
import PackageDescription

// MARK: - Binary Frameworks
//
// Releases publish the XCFramework as a GitHub release asset (see .github/workflows/release.yml
// and scripts/package-release.sh, which fill in the version and checksum below). A checkout that
// has built the framework locally (./scripts/build-xcframework.sh writes it to Frameworks/)
// uses that instead, so development and CI never download anything.
let releaseVersion = "0.3.0"
let abacusChecksum = "8c73272950f02b8fc401054f8ab76ccdfff117f6512fa621dfd3219d5b073bb8"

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
        )
    ],
    targets: [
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
        .testTarget(
            name: "AbacusTests",
            dependencies: [
                "Abacus"
            ],
            path: "Tests/AbacusTests"
        )
    ]
)
