// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "kyc_flutter",
    platforms: [
        .iOS("13.0")
    ],
    products: [
        .library(name: "kyc-flutter", targets: ["kyc_flutter"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework")
    ],
    targets: [
        .target(
            name: "kyc_flutter",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework")
            ],
            resources: [
                .process("PrivacyInfo.xcprivacy")
            ]
        )
    ]
)
