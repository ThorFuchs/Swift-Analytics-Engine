// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Probe",
    platforms: [.macOS(.v15), .iOS(.v18)],
    dependencies: [
        .package(url: "https://github.com/ThorFuchs/Swift-JSON.git",
                 revision: "656e1301be0bd26a3502f0c25e96aca2a2d3159d"),
        .package(url: "https://github.com/ThorFuchs/Swift-Pivot.git",
                 revision: "5f4530d56f252baefc0c2dee1f675b1b77e8bdf8")
    ],
    targets: [
        .executableTarget(name: "Probe", dependencies: [
            .product(name: "JSON", package: "Swift-JSON"),
            .product(name: "Pivot", package: "Swift-Pivot")
        ])
    ],
    swiftLanguageModes: [.v6]
)
