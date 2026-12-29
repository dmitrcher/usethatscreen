import UseThatScreenProtocol
import XCTest

final class VisibleTests: XCTestCase {
    func testMatchesTheProtocol() throws {
        XCTAssertEqual(MessageType.visible, 0x1A)
        XCTAssertEqual(Visible(true).encode(), Data([1]))
        XCTAssertFalse(try Visible(body: Data([0])).visible)
        XCTAssertTrue(try Visible(body: Data([1, 9])).visible)  // later versions may add fields
        XCTAssertThrowsError(try Visible(body: Data()))
    }
}
