// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MenuBarApp",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(url: "https://github.com/gavineadie/SatelliteKit", from: "2.1.0")
    ],
    targets: [
        .executableTarget(name: "MenuBarApp",
                          dependencies: [.product(name: "SatelliteKit", package: "SatelliteKit")],
                          path: "Sources/MenuBarApp")
    ]
)
