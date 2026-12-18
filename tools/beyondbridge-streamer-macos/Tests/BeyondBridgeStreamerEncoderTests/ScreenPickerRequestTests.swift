import XCTest
@testable import beyondbridge_streamer

final class ScreenPickerRequestTests: XCTestCase {
    func testSelectionPreservesUnsignedSpaceID() {
        let payload = Data(#"{"requestId":"x","action":"select","displayId":53,"spaceId":"18446744073709551615"}"#.utf8)
        let request = ScreenPickerRequest.decode(payload)
        XCTAssertEqual(request?.displayId, 53)
        XCTAssertEqual(request?.spaceId, "18446744073709551615")
    }
    func testInvalidAndOversizedRequestsAreRejected() {
        for text in [#"{"requestId":"x","action":"select","displayId":0,"spaceId":"1"}"#,
                     #"{"requestId":"x","action":"select","displayId":53,"spaceId":"-1"}"#,
                     #"{"requestId":"","action":"list"}"#,
                     #"{"requestId":"x","action":"erase"}"#] {
            XCTAssertNil(ScreenPickerRequest.decode(Data(text.utf8)))
        }
        XCTAssertNil(ScreenPickerRequest.decode(Data(repeating: 0, count: 4097)))
    }
}
