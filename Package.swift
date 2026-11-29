// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MacThermalMonitor",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "MacThermalMonitor", targets: ["MacThermalMonitor"])],
    targets: [
        .executableTarget(name: "MacThermalMonitor"),
        .testTarget(name: "MacThermalMonitorTests", dependencies: ["MacThermalMonitor"])
    ]
)
