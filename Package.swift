// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OldNumber",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "OldNumber", targets: ["OldNumber"]),
        .library(name: "OldNumberCore", targets: ["OldNumberCore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.12.0"),
    ],
    targets: [
        .target(name: "OldNumberCore", dependencies: [.product(name: "GRDB", package: "GRDB.swift")]),
        .executableTarget(name: "OldNumber", dependencies: ["OldNumberCore"]),
        .executableTarget(name: "oldnumber-scan", dependencies: ["OldNumberCore"], path: "Sources/Scan"),
        .testTarget(name: "OldNumberCoreTests", dependencies: ["OldNumberCore"]),
        .testTarget(
            name: "OldNumberTests", dependencies: ["OldNumber", "OldNumberCore"],
            // The Command Line Tools ship _Testing_Foundation without its module, so the overlay is off.
            swiftSettings: [.unsafeFlags(["-Xfrontend", "-disable-cross-import-overlays"])]
        ),
    ]
)
