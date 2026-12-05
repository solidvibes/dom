// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "DomCore",
    platforms: [.macOS(.v15), .iOS(.v26)],
    products: [
        .library(name: "DomCore", targets: ["DomCore"]),
        .library(name: "DomSorting", targets: ["DomSorting"]),
    ],
    targets: [
        .target(name: "DomCore"),
        .target(name: "DomSorting", dependencies: ["DomCore"]),
        .testTarget(name: "DomCoreTests", dependencies: ["DomCore"], resources: [.copy("CleanerLetters")]),
        .testTarget(name: "DomSortingTests", dependencies: ["DomSorting"], exclude: ["GoldenAnswers"]),
    ],
    swiftLanguageModes: [.v6]
)
