// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "jpsim-Yams",
    platforms: [
        .macOS(.v27),
        .iOS(.v27),
        .tvOS(.v27),
        .watchOS(.v27),
        .visionOS(.v27),
    ],
    products: [
        .library(name: "Yams", targets: ["Yams"])
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/lexer", branch: "main"),
        .package(url: "https://github.com/rule-codes/ordinal", branch: "main"),
        .package(url: "https://github.com/rule-codes/text", branch: "main"),
        .package(url: "https://github.com/rule-codes/yaml", branch: "main"),
        .package(url: "https://github.com/rule-codes/product", branch: "main", traits: ["Macro"]),
    ],
    targets: [
        .target(
            name: "Yams",
            dependencies: [
                .product(name: "Product Macro", package: "product"),
                .product(name: "Lexer", package: "lexer"),
                .product(name: "Ordinal", package: "ordinal"),
                .product(name: "Text", package: "text"),
                .product(name: "YAML", package: "yaml"),
            ]
        ),
        .testTarget(
            name: "YamsTests",
            dependencies: [.target(name: "Yams")],
            exclude: ["CMakeLists.txt"],
            resources: [.copy("Fixtures/SourceKitten#289/debug.yaml")]
        ),
        .testTarget(
            name: "Yams Fork Tests",
            dependencies: [.target(name: "Yams")]
        ),
    ],
    swiftLanguageModes: [.v6]
)

for target in package.targets where ![.system, .binary, .plugin, .macro, .test].contains(target.type) {
    target.swiftSettings =
        (target.swiftSettings ?? []) + [
            .strictMemorySafety(),
            .enableUpcomingFeature("ExistentialAny"),
            .enableUpcomingFeature("InternalImportsByDefault"),
            .enableUpcomingFeature("MemberImportVisibility"),
            .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            .enableUpcomingFeature("InferIsolatedConformances"),
            .enableExperimentalFeature("Lifetimes"),
            .treatAllWarnings(as: .error),
        ]
}
