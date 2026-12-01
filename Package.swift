// swift-tools-version: 5.9
// Lets `swift test` run the pure scheduling logic (Shared/Core) on a Mac.
// The iOS app does not use this package: Xcode compiles Shared/Core directly into the app.
import PackageDescription

let package = Package(
    name: "WakeLockCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [.library(name: "WakeLockCore", targets: ["WakeLockCore"])],
    targets: [
        .target(name: "WakeLockCore", path: "Shared/Core"),
        .testTarget(name: "WakeLockCoreTests", dependencies: ["WakeLockCore"], path: "Tests/WakeLockCoreTests"),
    ]
)
