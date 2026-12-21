// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "aqli_edge",
    platforms: [
        .macOS("14.0")
    ],
    products: [
        .library(name: "aqli-edge", targets: ["aqli_edge"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework")
    ],
    targets: [
        .target(
            name: "aqli_edge_runtime",
            path: "Sources/aqli_edge_runtime",
            publicHeadersPath: "include",
            cSettings: [
                .define("AQLI_EDGE_RUNTIME_BUILD")
            ]
        ),
        .target(
            name: "aqli_edge",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework"),
                "aqli_edge_runtime"
            ],
            path: "Sources/aqli_edge",
            resources: [
                .process("PrivacyInfo.xcprivacy")
            ]
        )
    ]
)
