// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "LCommon",
    products: [
        .library(
            name: "LCommon",
            targets: ["LCommon"]
        ),
    ],
    dependencies: [
        .package(path: "../CommonCore"),
    ],
    targets: [
        .target(
            name: "LCommon",
            dependencies: ["CommonCore"],
            swiftSettings: [
                .enableUpcomingFeature("ApproachableConcurrency"),
            ],
        ),
        .testTarget(
            name: "LCommonTests",
            dependencies: ["LCommon"]
        ),
    ]
)
