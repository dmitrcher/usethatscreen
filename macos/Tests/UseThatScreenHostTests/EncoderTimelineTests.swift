import CoreMedia
import XCTest
@testable import UseThatScreenHost

final class EncoderTimelineTests: XCTestCase {
    private func us(_ v: Int64) -> CMTime { CMTime(value: v, timescale: 1_000_000) }

    func testKeepsTheRealPaceWhileFramesKeepComing() {
        var t = EncoderTimeline(fps: 120)
        XCTAssertEqual(t.advance(to: us(5_000_000)), us(5_000_000))
        XCTAssertEqual(t.advance(to: us(5_008_333)), us(5_008_333))
        XCTAssertEqual(t.advance(to: us(5_020_000)), us(5_020_000))
    }

    func testAPauseCountsAsTwoFrames() {
        var t = EncoderTimeline(fps: 120)
        _ = t.advance(to: us(1_000_000))
        XCTAssertEqual(t.advance(to: us(31_000_000)), us(1_016_667))
        XCTAssertEqual(t.advance(to: us(31_008_000)), us(1_024_667))
    }

    func testAlwaysMovesForward() {
        var t = EncoderTimeline(fps: 60)
        var before = t.advance(to: us(1))
        for i in 2...50 { let now = t.advance(to: us(Int64(i))); XCTAssertGreaterThan(now, before); before = now }
    }
}
