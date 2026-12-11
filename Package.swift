// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "NotchFish",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.10.1"),
    ],
    targets: [
        .executableTarget(
            name: "NotchFish",
            dependencies: [.product(name: "Sparkle", package: "Sparkle")],
            path: "Sources/NotchFish",
            exclude: ["Resources"],
            linkerSettings: [
                .linkedFramework("Carbon"), .linkedFramework("CoreMediaIO"),
                // Sparkle.framework is embedded in NotchFish.app/Contents/Frameworks by build.sh.
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"]),
            ])
    ]
)
