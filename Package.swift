// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Keyglow",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Keyglow", targets: ["Keyglow"]),
        .library(name: "AlloyFPSKit", targets: ["AlloyFPSKit"]),
    ],
    targets: [
        .target(name: "AlloyFPSKit"),
        .executableTarget(name: "Keyglow", dependencies: ["AlloyFPSKit"]),
        .testTarget(name: "AlloyFPSKitTests", dependencies: ["AlloyFPSKit"]),
    ],
    swiftLanguageModes: [.v5]
)
