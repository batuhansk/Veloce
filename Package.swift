// swift-tools-version: 6.0
import PackageDescription
import Foundation

// The release workflow rewrites these two lines; edit them only by hand when
// cutting a release outside CI.
let version = "1.0.0"
let checksum = "5754d55aae94ac244a952146b1595a6f18afbc8f955ff0af603616edbe4c062b"

// Set VELOCE_LOCAL_CORE=1 to link the XCFramework produced by
// scripts/build-xcframework.sh instead of the released one.
let useLocalCore = ProcessInfo.processInfo.environment["VELOCE_LOCAL_CORE"] == "1"

let core: Target = useLocalCore
    ? .binaryTarget(name: "VeloceCore", path: "VeloceCore.xcframework")
    : .binaryTarget(
        name: "VeloceCore",
        url: "https://github.com/batuhansk/Veloce/releases/download/\(version)/VeloceCore.xcframework.zip",
        checksum: checksum
    )

let package = Package(
    name: "Veloce",
    platforms: [
        .iOS(.v15),
        .macOS(.v12),
        .macCatalyst(.v15),
    ],
    products: [
        .library(name: "Veloce", targets: ["Veloce"]),
    ],
    targets: [
        core,
        .target(name: "Veloce", dependencies: ["VeloceCore"]),
        .testTarget(name: "VeloceTests", dependencies: ["Veloce"]),
    ],
    swiftLanguageModes: [.v6]
)
