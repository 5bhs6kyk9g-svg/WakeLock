// swift-tools-version: 5.9
// Pure, UI-free logic for the Creator Browser proof of concept.
// No WebKit, no UIKit: everything here can be unit tested with `swift test` on a Mac
// (and, in principle, on Linux with Foundation).
import PackageDescription

let package = Package(
    name: "CreatorBrowserKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "CreatorBrowserKit", targets: ["CreatorBrowserKit"]),
    ],
    targets: [
        .target(
            name: "CreatorBrowserKit",
            resources: [.process("Resources")]
        ),
        .testTarget(
            name: "CreatorBrowserKitTests",
            dependencies: ["CreatorBrowserKit"]
        ),
    ]
)
