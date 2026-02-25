// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CarromBoard",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        .iOSApplication(
            name: "CarromBoard",
            targets: ["CarromBoard"],
            bundleIdentifier: "com.carrom.board",
            teamIdentifier: "",
            displayVersion: "1.0",
            bundleVersion: "1",
            appIcon: .placeholder(icon: .gamepad),
            accentColor: .presetColor(.red),
            supportedDeviceFamilies: [.pad],
            supportedInterfaceOrientations: [.landscapeLeft, .landscapeRight],
            capabilities: []
        )
    ],
    targets: [
        .executableTarget(
            name: "CarromBoard",
            path: "Sources"
        )
    ]
)
