// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "VeloceBenchmarks",
    platforms: [.macOS(.v15)],
    dependencies: [.package(path: "..")],
    targets: [
        .executableTarget(
            name: "VeloceBenchmarks",
            dependencies: [.product(name: "Veloce", package: "Veloce")]
        ),
    ]
)
