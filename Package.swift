// swift-tools-version: 5.10
import PackageDescription

// SIFT_CORE_ONLY=1 builds and tests the engine without the app (handy while iterating on SiftCore).
let coreOnly = Context.environment["SIFT_CORE_ONLY"] != nil

var products: [Product] = [
    .executable(name: "sift", targets: ["sift"]),
    .library(name: "SiftCore", targets: ["SiftCore"]),
]
var targets: [Target] = [
    .target(name: "SiftCore", resources: [.copy("Resources/cities.tsv")], linkerSettings: [.linkedLibrary("sqlite3")]),
    .executableTarget(name: "sift", dependencies: ["SiftCore"]),
    .testTarget(name: "SiftCoreTests", dependencies: ["SiftCore"]),
]
if !coreOnly {
    products.append(.executable(name: "SiftApp", targets: ["SiftApp"]))
    targets.append(.executableTarget(name: "SiftApp", dependencies: ["SiftCore"]))
}

let package = Package(name: "Sift", defaultLocalization: "en", platforms: [.macOS(.v14)], products: products, targets: targets)
