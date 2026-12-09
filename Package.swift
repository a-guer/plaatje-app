// swift-tools-version: 6.1
import PackageDescription

var products: [Product] = [
    .library(name: "PlaatjeCore", targets: ["PlaatjeCore"])
]

var targets: [Target] = [
    .target(name: "PlaatjeCore"),
    .testTarget(name: "PlaatjeCoreTests", dependencies: ["PlaatjeCore"]),
]

#if os(macOS)
products.append(.executable(name: "Plaatje", targets: ["Plaatje"]))
targets.append(
    .executableTarget(
        name: "Plaatje",
        dependencies: ["PlaatjeCore"],
        exclude: ["Resources/AppIcon.svg", "Resources/SimgeKatmanlari"],
        resources: [.copy("Resources/Fonts")]
    )
)
targets.append(.testTarget(name: "PlaatjeTests", dependencies: ["Plaatje", "PlaatjeCore"]))
#endif

let package = Package(
    name: "Plaatje",
    platforms: [.macOS("26.0")],
    products: products,
    targets: targets
)
