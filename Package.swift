// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Petal",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Petal",
            path: "Sources/Petal",
            swiftSettings: [.unsafeFlags(["-Osize"], .when(configuration: .release))],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("QuickLookUI"),
            ]
        )
    ]
)
