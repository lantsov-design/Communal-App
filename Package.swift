// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CommunalCalculations",
    platforms: [.macOS(.v12)],
    products: [
        .library(name: "CommunalCore", targets: ["CommunalCore"]),
        .executable(name: "CommunalCalculationsApp", targets: ["CommunalCalculationsApp"]),
        .executable(name: "CommunalCoreChecks", targets: ["CommunalCoreChecks"])
    ],
    targets: [
        .systemLibrary(name: "CSQLite", path: "Sources/CSQLite"),
        .target(name: "CommunalCore", dependencies: ["CSQLite"]),
        .executableTarget(name: "CommunalCalculationsApp", dependencies: ["CommunalCore"]),
        .executableTarget(name: "CommunalCoreChecks", dependencies: ["CommunalCore"]),
        .testTarget(name: "CommunalCoreTests", dependencies: ["CommunalCore"])
    ]
)
