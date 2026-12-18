// swift-tools-version: 5.9
import Foundation
import PackageDescription

private let streamerInfoPlistPath = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .appendingPathComponent("Support/StreamerInfo.plist")
    .path

private let viewerInfoPlistPath = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .appendingPathComponent("Support/ViewerInfo.plist")
    .path

let package = Package(
    name: "BeyondBridgeRemoteStreamerMacOS",
    platforms: [
        .macOS(.v13),
    ],
    products: [
        .library(
            name: "BeyondBridgeStreamerCore",
            targets: ["BeyondBridgeStreamerCore"]
        ),
        .executable(
            name: "beyondbridge-streamer",
            targets: ["beyondbridge-streamer"]
        ),
        .executable(
            name: "beyondbridge-viewer",
            targets: ["beyondbridge-viewer"]
        ),
    ],
    targets: [
        .target(
            name: "BeyondBridgeStreamerCore"
        ),
        .target(
            name: "CBeyondBridgeMacVDD",
            publicHeadersPath: "include",
            cSettings: [
                .unsafeFlags(["-fobjc-arc"]),
            ],
            linkerSettings: [
                .linkedFramework("Foundation"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("AppKit"),
            ]
        ),
        .executableTarget(
            name: "beyondbridge-streamer",
            dependencies: ["BeyondBridgeStreamerCore", "CBeyondBridgeMacVDD"],
            linkerSettings: [
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("VideoToolbox"),
                .linkedFramework("CoreMedia"),
                .linkedFramework("CoreVideo"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AppKit"),
                .linkedFramework("IOKit"),
                .linkedFramework("Carbon"),
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", streamerInfoPlistPath,
                    // Pre-login input marker used by Chromium Remote Desktop and RustDesk.
                    // It does not grant TCC permissions; those are still checked independently.
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__CGPreLoginApp",
                    "-Xlinker", "__cgpreloginapp",
                    "-Xlinker", "/dev/null",
                ]),
            ]
        ),
        .executableTarget(
            name: "beyondbridge-viewer",
            dependencies: ["BeyondBridgeStreamerCore"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("VideoToolbox"),
                .linkedFramework("CoreMedia"),
                .linkedFramework("CoreVideo"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("Carbon"),
                .linkedFramework("UniformTypeIdentifiers"),
                .linkedFramework("Network"),
                .unsafeFlags([
                    "-Xlinker", "-sectcreate",
                    "-Xlinker", "__TEXT",
                    "-Xlinker", "__info_plist",
                    "-Xlinker", viewerInfoPlistPath,
                ]),
            ]
        ),
        .testTarget(
            name: "BeyondBridgeStreamerCoreTests",
            dependencies: ["BeyondBridgeStreamerCore", "CBeyondBridgeMacVDD"]
        ),
        .testTarget(
            name: "BeyondBridgeStreamerEncoderTests",
            dependencies: ["beyondbridge-streamer"]
        ),
    ]
)
