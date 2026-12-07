// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "QuickDictation",
    platforms: [.macOS(.v26)],
    targets: [
        .target(name: "DictationCore"),
        .executableTarget(name: "QuickDictation", dependencies: ["DictationCore"]),
        .testTarget(name: "DictationCoreTests", dependencies: ["DictationCore"]),
    ]
)
