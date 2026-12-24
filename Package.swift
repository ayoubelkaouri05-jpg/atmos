// swift-tools-version:5.9
// Permet de tester la logique d'ATMOS sans Xcode : `swift test`.
// L'application elle-même se construit avec ATMOS.xcodeproj.
import PackageDescription

let package = Package(
    name: "AtmosCore",
    products: [.library(name: "AtmosCore", targets: ["AtmosCore"])],
    targets: [
        .target(
            name: "AtmosCore",
            path: ".",
            exclude: ["App", "Features", "Widgets", "Shared", "Tests", "Config", "Tools", "README.md",
                      "ATMOS.xcodeproj", "Services/LocationService.swift", "Services/NotificationService.swift"],
            sources: ["Core", "Models", "Services"]
        ),
        .testTarget(name: "AtmosCoreTests", dependencies: ["AtmosCore"], path: "Tests/Unit"),
    ]
)
