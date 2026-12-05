// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LumiCore", platforms: [.macOS(.v12), .iOS("15.5")],
    products: [.library(name: "LumiCore", targets: ["LumiCore"])],
    targets: [
        .target(name: "LumiCore", linkerSettings: [.linkedLibrary("sqlite3")]),
        .testTarget(name: "LumiCoreTests", dependencies: ["LumiCore"])
    ]
)
