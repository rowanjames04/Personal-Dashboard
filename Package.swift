// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PersonalDashboard",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "DashboardCore"),
        .executableTarget(name: "PersonalDashboard", dependencies: ["DashboardCore"]),
        .testTarget(name: "DashboardCoreTests", dependencies: ["DashboardCore"]),
    ]
)
