// swift-tools-version: 5.9
// Lets `swift test` run the PoC's pure nested-exception and schedule rules (Core/) on a Mac or
// Linux. The PoC app (project.yml) compiles Core/ directly into the app and its extensions.
//   cd poc/family-controls && swift test
import PackageDescription

let package = Package(
    name: "FCPoCCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [.library(name: "FCPoCCore", targets: ["FCPoCCore"])],
    targets: [
        .target(name: "FCPoCCore", path: "Core"),
        .testTarget(name: "FCPoCCoreTests", dependencies: ["FCPoCCore"], path: "Tests/FCPoCCoreTests"),
    ]
)
