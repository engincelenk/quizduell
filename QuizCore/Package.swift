// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "QuizCore",
    defaultLocalization: "de",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "QuizCore", targets: ["QuizCore"])],
    targets: [
        .target(name: "QuizCore", resources: [.process("Resources")]),
        .testTarget(name: "QuizCoreTests", dependencies: ["QuizCore"]),
    ]
)
