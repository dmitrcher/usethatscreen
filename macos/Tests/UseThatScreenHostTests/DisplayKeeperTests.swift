import XCTest
@testable import UseThatScreenHost

final class DisplayKeeperTests: XCTestCase {
    private final class Display {}
    private let tablet = Data([1]), phone = Data([2])

    func testOnlyTheSameDeviceTakesItsDisplayOnce() {
        let keeper = DisplayKeeper<Display>(), display = Display()
        keeper.keep(display, for: tablet)
        XCTAssertNil(keeper.take(phone))
        XCTAssertTrue(keeper.take(tablet) === display)
        XCTAssertNil(keeper.take(tablet))
    }

    func testReleasesADisplayNobodyTakes() {
        let keeper = DisplayKeeper<Display>()
        weak var released: Display?
        autoreleasepool {
            let display = Display()
            released = display
            keeper.keep(display, for: tablet, seconds: 0.1)
        }
        XCTAssertNotNil(released)
        let done = expectation(description: "released")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { done.fulfill() }
        wait(for: [done], timeout: 2)
        XCTAssertNil(released)
    }

    func testAnOldTimerLeavesANewerDisplayAlone() {
        let keeper = DisplayKeeper<Display>(), newer = Display()
        keeper.keep(Display(), for: tablet, seconds: 0.1)
        keeper.keep(newer, for: tablet, seconds: 5)
        Thread.sleep(forTimeInterval: 0.3)
        XCTAssertTrue(keeper.take(tablet) === newer)
    }
}
