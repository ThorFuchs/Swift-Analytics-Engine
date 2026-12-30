// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "AnalysisExamples",
    platforms: [.macOS(.v15), .iOS(.v18)],
    dependencies: [.package(name: "Swift-Analytics-Engine", path: "../..")],
    targets: [.executableTarget(name: "Example", dependencies: [
        .product(name: "Calculation", package: "Swift-Analytics-Engine")
    ])],
    swiftLanguageModes: [.v6]
)
