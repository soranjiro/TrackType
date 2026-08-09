// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TrackTypePrototype",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "TrackTypeCore", targets: ["TrackTypeCore"]),
        .executable(name: "TrackTypeApp", targets: ["TrackTypeApp"]),
        .executable(name: "TrackTypeCoreTests", targets: ["TrackTypeCoreTests"])
    ],
    targets: [
        .target(name: "TrackTypeCore"),
        .executableTarget(name: "TrackTypeApp", dependencies: ["TrackTypeCore"]),
        // This is an executable instead of an XCTest target so the project can
        // be verified with Apple's Command Line Tools, which do not ship XCTest.
        .executableTarget(name: "TrackTypeCoreTests", dependencies: ["TrackTypeCore"], path: "Tests/TrackTypeCoreTests")
    ]
)
