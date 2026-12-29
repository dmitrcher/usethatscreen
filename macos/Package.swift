// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "UseThatScreen",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "UseThatScreenProtocol", targets: ["UseThatScreenProtocol"]),
        .executable(name: "usethatscreen", targets: ["usethatscreen"]),
    ],
    targets: [
        .target(name: "UseThatScreenProtocol"),
        // Declarations for CoreGraphics' CGVirtualDisplay classes, which ship without public headers.
        .target(name: "CVirtualDisplay"),
        .target(
            name: "UseThatScreenHost",
            dependencies: ["UseThatScreenProtocol", "CVirtualDisplay"],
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

// The experimental native touch build, `NATIVE_TOUCH=1 scripts/bundle.sh`. It needs macOS 26 and the
// libraries NativeTouch/fetch.sh downloads; without the variable none of this exists. See docs/NATIVE-TOUCH.md.
if Context.environment["NATIVE_TOUCH"] == "1" {
    package.platforms = [.macOS("26.0"), .iOS(.v17)]
    package.dependencies += [
        .package(path: "NativeTouch/deps/AppleScreenSharing"),
        .package(path: "NativeTouch/deps/RemoteDesktopCore"),
    ]
    package.targets += [
        .target(
            name: "NativeTouchSupport",
            dependencies: ["UseThatScreenHost", "UseThatScreenProtocol",
                           .product(name: "AppleScreenSharing", package: "AppleScreenSharing"),
                           .product(name: "RemoteDesktopCore", package: "RemoteDesktopCore")],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(name: "NativeTouchSupportTests", dependencies: ["NativeTouchSupport"]),
    ]
    let app = package.targets.first { $0.name == "usethatscreen" }!
    app.dependencies.append("NativeTouchSupport")
    app.swiftSettings = (app.swiftSettings ?? []) + [.define("NATIVE_TOUCH")]
}
