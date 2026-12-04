// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PulseBar",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "PulseBarCore", targets: ["PulseBarCore"]),
        .executable(name: "PulseBar", targets: ["PulseBarApp"])
    ],
    targets: [
        .target(
            name: "PulseBarCore",
            path: "Sources/PulseBarCore"
        ),
        .executableTarget(
            name: "PulseBarApp",
            dependencies: ["PulseBarCore"],
            path: "Sources/PulseBarApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("IOKit"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .testTarget(
            name: "PulseBarCoreTests",
            dependencies: ["PulseBarCore"],
            path: "Tests/PulseBarCoreTests"
        )
    ]
)
