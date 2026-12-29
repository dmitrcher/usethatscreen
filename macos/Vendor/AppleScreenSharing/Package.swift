// swift-tools-version: 6.2
// Marionette's AppleScreenSharing (Apache-2.0), manifest cut down: no tests, no SSH transport.
import PackageDescription
let core: Target.Dependency = .product(name: "RemoteDesktopCore", package: "RemoteDesktopCore")
let package = Package(
    name: "AppleScreenSharing", defaultLocalization: "en", platforms: [.macOS(.v26)],
    products: [.library(name: "AppleScreenSharing", targets: ["AppleScreenSharing"])],
    dependencies: [.package(path: "../RemoteDesktopCore"), .package(path: "../SwiftSRTP"), .package(path: "../RemoteDesktopDecode"),
                   .package(url: "https://github.com/attaswift/BigInt.git", from: "5.7.0")],
    targets: [
        .target(name: "ARDProtocol", dependencies: [core], resources: [.process("Resources")], linkerSettings: [.linkedLibrary("z")]),
        .target(name: "ARDCrypto", dependencies: ["ARDProtocol", .product(name: "BigInt", package: "BigInt")]),
        .target(name: "AppleScreenSharing", dependencies: ["ARDProtocol", "ARDCrypto", core,
            .product(name: "SwiftSRTP", package: "SwiftSRTP"), .product(name: "RemoteDesktopDecode", package: "RemoteDesktopDecode")],
            resources: [.process("Resources")]),
    ], swiftLanguageModes: [.v6])
