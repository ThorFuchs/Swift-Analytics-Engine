// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Consumer",
    platforms: [.macOS(.v15), .iOS(.v18)],
    dependencies: [.package(name: "Swift-Calculation", path: "../..")],
    targets: [
        .executableTarget(name: "Consumer", dependencies: [
            .product(name: "Calculation", package: "Swift-Calculation")
        ]),
        .testTarget(name: "ConsumerTests", dependencies: [
            "Consumer", .product(name: "Calculation", package: "Swift-Calculation")
        ])
    ],
    swiftLanguageModes: [.v6]
)
