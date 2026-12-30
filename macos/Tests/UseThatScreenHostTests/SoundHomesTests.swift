import XCTest
@testable import UseThatScreenHost

final class SoundHomesTests: XCTestCase {
    private let displays: [CGDirectDisplayID: CGRect] = [2: CGRect(x: -900, y: 0, width: 900, height: 1400), 3: CGRect(x: -1700, y: 0, width: 800, height: 1500)]
    private let mac = CGRect(x: 100, y: 100, width: 600, height: 400), tablet = CGRect(x: -800, y: 100, width: 600, height: 400)
    private let phone = CGRect(x: -1690, y: 100, width: 600, height: 400)

    func testSoundFollowsAWindow() {
        var h = SoundHomes()
        h.update(windows: [(10, mac)], displays: displays)
        XCTAssertEqual(h.display, [:])
        h.update(windows: [(10, tablet), (11, phone)], displays: displays)
        XCTAssertEqual(h.display, [10: 2, 11: 3])
        h.update(windows: [(10, mac), (11, phone)], displays: displays)
        XCTAssertEqual(h.display, [11: 3])
    }

    func testTheLargestWindowDecidesAndEqualOnesKeepTheSoundInPlace() {
        var h = SoundHomes()
        h.update(windows: [(10, tablet), (10, mac.insetBy(dx: 200, dy: 100))], displays: displays)
        XCTAssertEqual(h.display, [10: 2])
        h.update(windows: [(10, tablet), (10, mac.insetBy(dx: -5, dy: -5))], displays: displays)
        XCTAssertEqual(h.display, [10: 2], "about the same size")
        h.update(windows: [(10, tablet), (10, mac.insetBy(dx: -200, dy: -100))], displays: displays)
        XCTAssertEqual(h.display, [:])
    }

    func testAMinimizedWindowKeepsItsPlaceUntilTheDeviceOrTheAppIsGone() {
        var h = SoundHomes()
        h.update(windows: [(10, tablet), (11, tablet)], displays: displays)
        h.update(windows: [], displays: displays)
        XCTAssertEqual(h.display, [10: 2, 11: 2])
        h.forget { $0 == 11 }
        XCTAssertEqual(h.display, [10: 2])
        h.update(windows: [], displays: [3: displays[3]!])
        XCTAssertEqual(h.display, [:])
    }
}
