// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "SnakeByteKit",
    platforms: [.iOS("27.0"), .macOS("27.0"), .tvOS("27.0"), .visionOS("27.0")],
    products: [.library(name: "SnakeByteKit", targets: ["SnakeByteKit", "SnakeByteArt"])],
    targets: [
        // Without the optimizer it takes far too long to work out the pictures when the game starts, and to play hundreds of games in
        // the tests
        .target(name: "SnakeByteKit", swiftSettings: [.unsafeFlags(["-O"])]),
        .target(name: "SnakeByteArt", dependencies: ["SnakeByteKit"], swiftSettings: [.unsafeFlags(["-O"])]),
        .testTarget(name: "SnakeByteKitTests", dependencies: ["SnakeByteKit", "SnakeByteArt"], resources: [.copy("Recordings")]),
    ]
)
