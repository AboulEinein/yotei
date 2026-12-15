// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "Yotei",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(
            name: "YoteiCore",
            targets: ["YoteiCore"]
        ),
        .executable(
            name: "YoteiApp",
            targets: ["YoteiApp"]
        )
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.4")
    ],
    targets: [
        .target(
            name: "YoteiCore",
            linkerSettings: [
                .linkedFramework("EventKit"),
                .linkedFramework("AppKit"),
                .linkedFramework("CoreGraphics")
            ]
        ),
        .executableTarget(
            name: "YoteiApp",
            dependencies: [
                "YoteiCore",
                .product(name: "Sparkle", package: "Sparkle")
            ],
            linkerSettings: [
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])
            ]
        ),
        .testTarget(
            name: "YoteiCoreTests",
            dependencies: ["YoteiCore"]
        )
    ]
)
