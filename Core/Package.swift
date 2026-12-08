// swift-tools-version: 6.2
// Núcleo de EconoMy: lógica pura en Swift (solo Foundation).
// Compila y se prueba en Windows, Linux y en plataformas Apple.

import PackageDescription

let package = Package(
    name: "EconoMyCore",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "EconoMyCore", targets: ["EconoMyCore"]),
    ],
    targets: [
        .target(name: "EconoMyCore"),
        .testTarget(name: "EconoMyCoreTests", dependencies: ["EconoMyCore"]),
    ]
)
