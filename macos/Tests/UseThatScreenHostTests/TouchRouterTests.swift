import XCTest
@testable import UseThatScreenHost

final class TouchRouterTests: XCTestCase {
    func testAGestureKeepsThePathItStartedOn() {
        var r = TouchRouter()
        XCTAssertEqual(r.route(anyDown: true, canStart: { false }, isAlive: { true }), .simulated)
        XCTAssertEqual(r.route(anyDown: true, canStart: { true }, isAlive: { true }), .simulated)
        XCTAssertEqual(r.route(anyDown: false, canStart: { true }, isAlive: { true }), .simulated)
        XCTAssertEqual(r.route(anyDown: true, canStart: { true }, isAlive: { true }), .native)
        XCTAssertEqual(r.route(anyDown: true, canStart: { false }, isAlive: { true }), .native)
        XCTAssertEqual(r.route(anyDown: false, canStart: { false }, isAlive: { true }), .native)
        XCTAssertEqual(r.route(anyDown: true, canStart: { false }, isAlive: { true }), .simulated)
    }

    func testALostConnectionDiscardsTheRestOfTheGesture() {
        var r = TouchRouter()
        XCTAssertEqual(r.route(anyDown: true, canStart: { true }, isAlive: { true }), .native)
        XCTAssertEqual(r.route(anyDown: true, canStart: { false }, isAlive: { false }), .discard)
        XCTAssertEqual(r.route(anyDown: true, canStart: { true }, isAlive: { true }), .discard)
        XCTAssertEqual(r.route(anyDown: false, canStart: { true }, isAlive: { true }), .discard)
        XCTAssertEqual(r.route(anyDown: true, canStart: { false }, isAlive: { false }), .simulated)
    }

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
