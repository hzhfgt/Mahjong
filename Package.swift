// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MahjongCore",
    platforms: [.macOS(.v13), .iOS(.v16)],
    targets: [
        .target(name: "MahjongCore", path: "Mahjong/Core", resources: [.process("Vendor")]),
        .testTarget(name: "CoreTests", dependencies: ["MahjongCore"], path: "Tests")
    ]
)
