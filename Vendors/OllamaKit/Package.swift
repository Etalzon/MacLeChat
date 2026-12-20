// swift-tools-version: 6.0
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "OllamaKit",
    platforms: [
        .iOS(.v15),
        .macOS(.v12),
        .macCatalyst(.v15)
    ],
    products: [
        .library(
            name: "OllamaKit",
            targets: ["OllamaKit"]),
    ],
    // Aucune dépendance externe (le plugin de documentation n'était pas utilisé)
    dependencies: [],
    targets: [
        .target(
            name: "OllamaKit",
            dependencies: []),
        .testTarget(
            name: "OllamaKitTests",
            dependencies: ["OllamaKit"]),
    ]
)
