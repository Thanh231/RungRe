// swift-tools-version:5.9
import PackageDescription

// Chỉ dùng để chạy test phần logic (swift test). App iPhone được build từ project.yml.
let package = Package(
    name: "NavCore",
    platforms: [.macOS(.v13), .iOS(.v17)],
    targets: [
        .target(name: "NavCore", path: "NavCore"),
        .testTarget(name: "NavCoreTests", dependencies: ["NavCore"], path: "Tests/NavCoreTests"),
    ]
)
