// swift-tools-version: 6.2
// The Mac app, split in two:
//   MitraCore  rules with no windows or hardware, so every rule can be tested quickly
//   Mitra      the real app: hotkey, microphone, speaker, notch and settings
import PackageDescription

let package = Package(
  name: "Mitra",
  platforms: [.macOS(.v26)],
  targets: [
    .target(name: "MitraCore"),
    .executableTarget(name: "Mitra", dependencies: ["MitraCore"]),
    .testTarget(name: "MitraCoreTests", dependencies: ["MitraCore"]),
  ]
)
