// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "UseThatScreen",
    platforms: [.macOS(.v26), .iOS(.v17)],
    products: [
        .library(name: "UseThatScreenProtocol", targets: ["UseThatScreenProtocol"]),
        .executable(name: "usethatscreen", targets: ["usethatscreen"]),
    ],
    dependencies: [
        .package(path: "Vendor/AppleScreenSharing"),
        .package(path: "Vendor/RemoteDesktopCore"),
    ],
    targets: [
        .target(name: "UseThatScreenProtocol"),
        // Declarations for CoreGraphics' CGVirtualDisplay classes, which ship without public headers.
        .target(name: "CVirtualDisplay"),
        .target(
            name: "UseThatScreenHost",
            dependencies: ["UseThatScreenProtocol", "CVirtualDisplay",
                           .product(name: "AppleScreenSharing", package: "AppleScreenSharing"),
                           .product(name: "RemoteDesktopCore", package: "RemoteDesktopCore")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "usethatscreen",
            dependencies: ["UseThatScreenHost", "UseThatScreenProtocol"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(name: "UseThatScreenProtocolTests", dependencies: ["UseThatScreenProtocol"]),
        .testTarget(name: "UseThatScreenHostTests", dependencies: ["UseThatScreenHost"]),
    ]
)
