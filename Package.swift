// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "NotchFish",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "NotchFish", path: "Sources/NotchFish", exclude: ["Resources"],
                          linkerSettings: [.linkedFramework("Carbon"), .linkedFramework("CoreMediaIO")])
    ]
)
