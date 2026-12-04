// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AntigravityQuota",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(
            name: "AntigravityQuota",
            targets: ["AntigravityQuota"]
        ),
        .executable(
            name: "AntigravityQuotaWidgetExtension",
            targets: ["AntigravityQuotaWidgetExtension"]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0")
    ],
    targets: [
        .target(
            name: "AntigravityQuotaCore",
            dependencies: [],
            path: "Sources/AntigravityQuotaCore"
        ),
        .executableTarget(
            name: "AntigravityQuota",
            dependencies: [
                "AntigravityQuotaCore",
                .product(name: "Sparkle", package: "Sparkle")
            ],
            path: "Sources/AntigravityQuota",
            resources: [
                .process("Resources")
            ]
        ),
        .executableTarget(
            name: "AntigravityQuotaWidgetExtension",
            dependencies: ["AntigravityQuotaCore"],
            path: "Sources/AntigravityQuotaWidget",
            linkerSettings: [
                .unsafeFlags(["-Xlinker", "-e", "-Xlinker", "_NSExtensionMain"])
            ]
        ),
        .testTarget(
            name: "AntigravityQuotaTests",
            dependencies: ["AntigravityQuotaCore", "AntigravityQuota"],
            path: "Tests/AntigravityQuotaTests"
        )
    ]
)
