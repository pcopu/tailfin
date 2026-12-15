// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TailfinNative",
    platforms: [.macOS(.v13)],
    products: [.library(name: "TailfinCore", targets: ["TailfinCore"]),
               .executable(name: "TailfinStudio", targets: ["TailfinStudio"]),
               .executable(name: "TailfinMetal", targets: ["TailfinMetal"]),
               .executable(name: "TailfinReplay", targets: ["TailfinReplay"])],
    targets: [.executableTarget(name: "TailfinStudio"),
              .systemLibrary(name: "CZlib"), .target(name: "TailfinCore", dependencies: ["CZlib"], resources: [.copy("AuthoredRecipes")]),
              .executableTarget(name: "TailfinMetal", dependencies: ["TailfinCore"]),
              .executableTarget(name: "TailfinReplay", dependencies: ["TailfinCore"])]
)
