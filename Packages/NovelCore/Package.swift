// swift-tools-version: 6.4
// NovelCore: data model, file I/O, search, character count, snapshots. Foundation only.
import PackageDescription

// Linux (cloud sessions) builds only the library and unit tests: the dummy generator and
// the performance tests use macOS-only Foundation and XCTest APIs.
#if canImport(Darwin)
let macOnlyProducts: [Product] = [
  // Dummy project generator for performance measurement. Not part of the app.
  .executable(name: "make-dummy-novel", targets: ["MakeDummyNovel"])
]
let macOnlyTargets: [Target] = [
  .executableTarget(name: "MakeDummyNovel", dependencies: ["NovelCore"]),
  // Performance measurement. Excluded from normal tests; Scripts/perf.sh runs it in a release build.
  .testTarget(name: "NovelCorePerformanceTests", dependencies: ["NovelCore"]),
]
#else
let macOnlyProducts: [Product] = []
let macOnlyTargets: [Target] = []
#endif

let package = Package(
  name: "NovelCore",
  // Including iOS turns any macOS-only API slipping in into an immediate compile error.
  platforms: [.macOS(.v27), .iOS(.v27)],
  products: [
    .library(name: "NovelCore", targets: ["NovelCore"])
  ] + macOnlyProducts,
  targets: [
    .target(name: "NovelCore"),
    .testTarget(name: "NovelCoreTests", dependencies: ["NovelCore"]),
  ] + macOnlyTargets
)
