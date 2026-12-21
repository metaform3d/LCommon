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
    targets: [
        .target(
            name: "LCommon",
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
