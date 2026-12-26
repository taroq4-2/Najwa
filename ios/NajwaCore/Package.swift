// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "NajwaCore",
    defaultLocalization: "ar",
    platforms: [.iOS(.v26), .macOS(.v15), .watchOS(.v26)],
    products: [.library(name: "NajwaCore", targets: ["NajwaCore"])],
    targets: [
        .target(name: "NajwaCore"),
        .testTarget(name: "NajwaCoreTests", dependencies: ["NajwaCore"], resources: [.copy("Resources/golden.json"), .copy("Resources/old")]),
    ],
    swiftLanguageModes: [.v5]
)
