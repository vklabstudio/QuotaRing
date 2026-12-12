// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "QuotaRing",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "QuotaRing", path: "Sources/QuotaRing")
    ]
)
