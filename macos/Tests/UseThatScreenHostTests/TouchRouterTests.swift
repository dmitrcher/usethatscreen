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
}
