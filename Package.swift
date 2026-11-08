// swift-tools-version:6.0
// Logic-only package: compiles the UI-free sources (Models, Services, Utilities)
// so the unit tests can run on macOS with `swift test`, without an iOS simulator.
// The iOS app itself is built from project.yml (XcodeGen).
import PackageDescription

let package = Package(
    name: "FinanceLogic",
    platforms: [.macOS(.v15)],
    products: [.library(name: "FinanceLogic", targets: ["FinanceLogic"])],
    dependencies: [
        .package(url: "https://github.com/CoreOffice/CoreXLSX.git", from: "0.14.2")
    ],
    targets: [
        .target(
            name: "FinanceLogic",
            dependencies: ["CoreXLSX"],
            path: "Finanzas",
            exclude: ["App", "Views", "Components", "Theme", "Preview", "Resources", "Info.plist", "Finanzas.entitlements"],
            sources: ["Models", "Services", "Utilities"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "FinanceLogicTests",
            dependencies: ["FinanceLogic"],
            path: "FinanzasTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
