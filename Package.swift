// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "TouchDeck",
    platforms: [.macOS(.v14)],
    targets: [
        // Private-framework bindings: MultitouchSupport, DisplayServices, CoreAudio helpers.
        .target(
            name: "CTouch",
            linkerSettings: [
                .unsafeFlags(["-F/System/Library/PrivateFrameworks"]),
                .linkedFramework("MultitouchSupport"),
                .linkedFramework("DisplayServices"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("CoreGraphics"),
            ]
        ),
        // Pure logic (geometry, panels, typing guard, touch tracking). Foundation only.
        .target(name: "TouchDeckCore"),
        .executableTarget(
            name: "TouchDeck",
            dependencies: ["CTouch", "TouchDeckCore"]
        ),
        .testTarget(
            name: "TouchDeckCoreTests",
            dependencies: ["TouchDeckCore"]
        ),
    ]
)
