// swift-tools-version: 6.4
import PackageDescription

// Every target is nonisolated by default (§6.1). No target sets .defaultIsolation(MainActor.self).
let strict: [SwiftSetting] = [
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("MemberImportVisibility"),
    .enableUpcomingFeature("ExistentialAny"),
]

let package = Package(
    name: "TrackerKit",
    platforms: [.iOS(.v27), .macOS(.v27)],                 // .v27 needs tools 6.4 (23 §2.1)
    products: [
        .library(name: "TrackerKit", targets: ["TrackerKit"]),
        .library(name: "TrackerIntents", targets: ["TrackerIntents"]),
        .library(name: "TrackerIntelligence", targets: ["TrackerIntelligence"]),
    ],
    targets: [
        .target(name: "TrackerKit", resources: [.process("Resources")], swiftSettings: strict),
        .target(name: "TrackerIntents", dependencies: ["TrackerKit"], swiftSettings: strict),        // files: #if canImport(AppIntents)
        .target(name: "TrackerIntelligence", dependencies: ["TrackerKit"], swiftSettings: strict),   // files: #if canImport(FoundationModels)
        .testTarget(name: "TrackerKitTests", dependencies: ["TrackerKit"],
                    resources: [.copy("Fixtures")], swiftSettings: strict),
    ],
    swiftLanguageModes: [.v6]
)
