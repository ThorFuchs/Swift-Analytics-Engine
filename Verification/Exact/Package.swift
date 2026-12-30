// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ExactExample",
    platforms: [.macOS(.v15), .iOS(.v18)],
    dependencies: [.package(name: "Swift-Analytics-Engine", path: "../..")],
    targets: [.executableTarget(name: "ExactExample", dependencies: [
        .product(name: "Calculation", package: "Swift-Analytics-Engine"),
        .product(name: "CalculationTool", package: "Swift-Analytics-Engine")
    ])],
    swiftLanguageModes: [.v6]
)
