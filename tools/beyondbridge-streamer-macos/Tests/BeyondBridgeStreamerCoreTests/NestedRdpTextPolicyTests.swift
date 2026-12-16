import XCTest
@testable import BeyondBridgeStreamerCore

final class NestedRdpTextPolicyTests: XCTestCase {
    func testCommittedChineseAndMixedTextUseUnicodeModeInWindowsApp() {
        for text in ["中文", "你好 Windows 11！", "aA@中文😀"] {
            XCTAssertTrue(NestedRdpTextPolicy.needsUnicodeKeyboardMode(bundleIdentifier: "com.microsoft.rdc.macos", text: text))
        }
    }

    func testOrdinaryMacAppsAndLoginAreUnaffected() {
        for bundle in [nil, "com.apple.TextEdit", "com.apple.loginwindow", "com.microsoft.VSCode"] {
            XCTAssertFalse(NestedRdpTextPolicy.needsUnicodeKeyboardMode(bundleIdentifier: bundle, text: "中文"))
        }
    }

    func testControlOnlyInputDoesNotSwitchKeyboardMode() {
        for text in ["", "\r\n", "\t", "\u{0008}"] {
            XCTAssertFalse(NestedRdpTextPolicy.needsUnicodeKeyboardMode(bundleIdentifier: "com.microsoft.rdc.macos", text: text))
        }
    }
}
