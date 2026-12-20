// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "SocialDarkroom",
  platforms: [
    .macOS(.v15),
  ],
  products: [
    .executable(name: "SocialDarkroom", targets: ["SocialDarkroom"]),
  ],
  dependencies: [
    .package(url: "https://github.com/FluidGroup/Brightroom", from: "6.3.1"),
  ],
  targets: [
    .executableTarget(
      name: "SocialDarkroom",
      dependencies: [
        .product(name: "BrightroomParametric", package: "Brightroom"),
      ],
      path: "Sources/SocialDarkroom"
    ),
  ]
)
