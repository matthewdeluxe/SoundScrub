// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SoundScrub",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "SoundScrubCore", targets: ["SoundScrubCore"]),
        .executable(name: "SoundScrubApp", targets: ["SoundScrubApp"]),
        .executable(name: "soundscrub-bench", targets: ["soundscrub-bench"]),
    ],
    dependencies: [
        // MIT licensed. Only the benchmark tool depends on it, so Core stays dependency-free.
        .package(url: "https://github.com/argmaxinc/WhisperKit.git", from: "0.9.0"),
    ],
    targets: [
        .target(name: "SoundScrubCore"),
        .executableTarget(name: "SoundScrubApp", dependencies: ["SoundScrubCore"]),
        .executableTarget(
            name: "soundscrub-bench",
            dependencies: [
                "SoundScrubCore",
                .product(name: "WhisperKit", package: "WhisperKit"),
            ]
        ),
        .testTarget(name: "SoundScrubCoreTests", dependencies: ["SoundScrubCore"]),
    ]
)
