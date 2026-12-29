import XCTest
@testable import NativeTouchSupport

final class TouchSlotsTests: XCTestCase {
    func testSlotsAreStableReusedAndLimited() {
        var s = TouchSlots()
        XCTAssertEqual(s.slot(for: 200, lifting: false), 0)
        XCTAssertEqual(s.slot(for: 7, lifting: false), 1)
        XCTAssertEqual(s.slot(for: 200, lifting: false), 0)
        XCTAssertEqual(s.slot(for: 200, lifting: true), 0)
        XCTAssertEqual(s.slot(for: 7, lifting: false), 1)
        XCTAssertEqual(s.slot(for: 9, lifting: false), 0)
        for id in 20..<23 { XCTAssertNotNil(s.slot(for: UInt8(id), lifting: false)) }
        XCTAssertNil(s.slot(for: 50, lifting: false))
        XCTAssertNil(s.slot(for: 51, lifting: true))
    }
}
