// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SQCSwiftyJSON",
    platforms: [
        .iOS(.v15),
        .macOS(.v12)
    ],
    products: [
        .library(name: "SQCSwiftyJSON", targets: ["SQCSwiftyJSON"]),
    ],
    targets: [
        .target(name: "SQCSwiftyJSON", path: "Sources/SQCSwiftyJSON"),
    ]
)
