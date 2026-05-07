// swift-tools-version: 5.10

import PackageDescription

let package = Package(
    name: "VoiceKey",
    platforms: [
        .macOS("15.0")
    ],
    products: [
        .executable(name: "VoiceKey", targets: ["VoiceKey"])
    ],
    dependencies: [
        .package(url: "https://github.com/soniqo/speech-swift", from: "0.0.12")
    ],
    targets: [
        .executableTarget(
            name: "VoiceKey",
            dependencies: [
                .product(name: "AudioCommon", package: "speech-swift"),
                .product(name: "ParakeetASR", package: "speech-swift")
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon"),
                .linkedFramework("Security")
            ]
        )
    ]
)
