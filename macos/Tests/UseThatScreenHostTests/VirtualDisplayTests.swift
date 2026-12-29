import XCTest
@testable import UseThatScreenHost

final class VirtualDisplayTests: XCTestCase {
    func testFindsARepeatedUnitNumber() throws {
        // As seen with a phone (118) and a reconnected tablet (125).
        XCTAssertTrue(try VirtualDisplay.sharesUnit(125, among: [(1, 0), (118, 6), (125, 6)]))
        XCTAssertFalse(try VirtualDisplay.sharesUnit(127, among: [(1, 0), (126, 5), (127, 6)]))
        XCTAssertFalse(try VirtualDisplay.sharesUnit(1, among: [(1, 0), (118, 6), (125, 6)]))
        XCTAssertThrowsError(try VirtualDisplay.sharesUnit(9, among: [(1, 0)]))
    }
}
