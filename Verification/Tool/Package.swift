// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ToolExample",
    platforms: [.macOS(.v15), .iOS(.v18)],
    dependencies: [.package(name: "Swift-Calculation", path: "../..")],
    targets: [.executableTarget(name: "ToolExample", dependencies: [
        .product(name: "Calculation", package: "Swift-Calculation"),
        .product(name: "CalculationTool", package: "Swift-Calculation")
    ])],
    swiftLanguageModes: [.v6]
)
