// swift-tools-version: 6.0
import PackageDescription

// Everything about the app that is not on the screen. A package of its own, so
// that `swift test` can try it on a Mac against a real server, without a phone.
let package = Package(
    name: "TobanKit",
    platforms: [.iOS(.v18), .macOS(.v14)],
    products: [.library(name: "TobanKit", targets: ["TobanKit"])],
    targets: [
        .target(name: "TobanKit"),
        .testTarget(name: "TobanKitTests", dependencies: ["TobanKit"], resources: [.copy("Fixtures")]),
    ]
)
