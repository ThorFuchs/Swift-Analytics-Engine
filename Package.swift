// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Swift-Calculation",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [.library(name: "Calculation", targets: ["Calculation"])],
    targets: [
        .target(name: "Calculation"),
        .testTarget(name: "CalculationTests", dependencies: ["Calculation"])
    ],
    swiftLanguageModes: [.v6]
)
