// swift-tools-version: 6.0
import PackageDescription

let swift5: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
  name: "AccessLens",
  platforms: [.macOS(.v14)],
  targets: [
    .target(name: "AccessLensCore", swiftSettings: swift5),
    .target(name: "AccessLensUI", dependencies: ["AccessLensCore"], swiftSettings: swift5),
    .executableTarget(name: "AccessLens", dependencies: ["AccessLensUI"], swiftSettings: swift5),
    .executableTarget(name: "AccessLensSnapshots", dependencies: ["AccessLensUI"], swiftSettings: swift5),
    .executableTarget(name: "AccessLensSelfTest", dependencies: ["AccessLensCore", "AccessLensUI"], swiftSettings: swift5),
  ]
)
