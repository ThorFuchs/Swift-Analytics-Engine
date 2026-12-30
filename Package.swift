// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Swift-Analytics-Engine",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "Calculation", targets: ["Calculation"]),
        .library(name: "CalculationTool", targets: ["CalculationTool"])
    ],
    targets: [
        .target(name: "Calculation"),
        .target(name: "CalculationTool", dependencies: ["Calculation"]),
        .testTarget(name: "CalculationTests", dependencies: ["Calculation"]),
        .testTarget(name: "CalculationToolTests", dependencies: ["CalculationTool", "Calculation"])
    ],
    swiftLanguageModes: [.v6]
)
