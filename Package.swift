// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AskChats",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "AskChats", targets: ["AskChats"]),
        .library(name: "AskChatsCore", targets: ["AskChatsCore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", from: "7.12.0"),
    ],
    targets: [
        .target(name: "AskChatsCore", dependencies: [.product(name: "GRDB", package: "GRDB.swift")]),
        .executableTarget(name: "AskChats", dependencies: ["AskChatsCore"]),
        // Named so that it cannot collide with `AskChats` on a disk that ignores case. Shipped as `askchats`.
        .executableTarget(name: "AskChatsTool", dependencies: ["AskChatsCore"]),
        .testTarget(name: "AskChatsCoreTests", dependencies: ["AskChatsCore"]),
        .testTarget(
            name: "AskChatsTests", dependencies: ["AskChats", "AskChatsCore"],
            // The Command Line Tools ship _Testing_Foundation without its module, so the overlay is off.
            swiftSettings: [.unsafeFlags(["-Xfrontend", "-disable-cross-import-overlays"])]
        ),
    ]
)
