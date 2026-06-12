// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "DockerMenuMeter",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "DockerMenuMeter", targets: ["DockerMenuMeter"])
    ],
    targets: [
        .executableTarget(
            name: "DockerMenuMeter"
        ),
        .testTarget(
            name: "DockerMenuMeterTests",
            dependencies: ["DockerMenuMeter"]
        )
    ]
)
