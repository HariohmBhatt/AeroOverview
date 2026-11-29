// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "AeroOverview",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "AeroOverview", targets: ["AeroOverview"]),
        .executable(name: "aero-swipe", targets: ["AeroSwipe"]),
    ],
    targets: [
        // Shared constants: bundle id, notification names. Owned by the integrator; change only via CONTRACT.md.
        .target(name: "OverviewIPC", path: "Sources/OverviewIPC"),
        // Overview overlay app (owned by the overview agent).
        .executableTarget(name: "AeroOverview", dependencies: ["OverviewIPC"], path: "Sources/AeroOverview",
                          exclude: ["Designs/DESIGN_CONTRACT.md"]),
        .testTarget(name: "AeroOverviewTests", dependencies: ["AeroOverview"]),
        // Four-finger swipe daemon (owned by the gesture agent).
        // C shim over the private MultitouchSupport.framework (dlopen'd at runtime; owned by the gesture agent).
        .target(name: "CMultitouch", path: "Sources/CMultitouch"),
        .executableTarget(
            name: "AeroSwipe", dependencies: ["OverviewIPC", "CMultitouch"], path: "Sources/AeroSwipe",
            linkerSettings: [.linkedFramework("AppKit"), .linkedFramework("IOKit")]),
        .testTarget(name: "AeroSwipeTests", dependencies: ["AeroSwipe", "CMultitouch"], path: "Tests/AeroSwipeTests"),
    ],
    swiftLanguageModes: [.v5]
)
