import UseThatScreenProtocol
import XCTest
@testable import UseThatScreenHost

final class StreamProfileTests: XCTestCase {
    private func mode(_ rc: StreamProfile.RateControl, _ link: Link) -> [Bool] {
        var p = StreamProfile()
        p.rateControl = rc
        let m = p.encoderMode(codec: .hevc, width: 2944, height: 1840, fps: 120, link: link)
        return [m.lowLatency, m.capped]
    }

    func testAutomaticKeepsTheAppsRuleAndChoicesOverrideIt() {
        XCTAssertEqual(mode(.automatic, .loopback), [false, false])
        XCTAssertEqual(mode(.automatic, .network), [true, true])
        for link in [Link.loopback, .network] {
            XCTAssertEqual(mode(.lowLatency, link), [true, true])
            XCTAssertEqual(mode(.standard, link), [false, false])
            XCTAssertEqual(mode(.standardCapped, link), [false, true])
        }
    }

    func testProfilesAreReadSeparatelyWithSafeDefaults() throws {
        let name = "StreamProfileTests"
        let d = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { d.removePersistentDomain(forName: name) }
        XCTAssertEqual(StreamProfile(defaults: d, prefix: "wifi"), StreamProfile())
        XCTAssertEqual(StreamProfile(defaults: d, prefix: "wifi", fallback: .wifiDefault), .wifiDefault)
        d.set(0, forKey: "wifi.maxFps")
        XCTAssertEqual(StreamProfile(defaults: d, prefix: "wifi", fallback: .wifiDefault).maxFps, 0)
        d.set("standard", forKey: "wifi.rateControl")
        d.set(60, forKey: "wifi.maxFps")
        d.set(99, forKey: "wifi.framesInFlight")
        d.set("nonsense", forKey: "usb.rateControl")
        let wifi = StreamProfile(defaults: d, prefix: "wifi")
        XCTAssertEqual(wifi.rateControl, .standard)
        XCTAssertEqual(wifi.maxFps, 60)
        XCTAssertEqual(wifi.framesInFlight, 8)
        XCTAssertEqual(StreamProfile(defaults: d, prefix: "usb"), StreamProfile())
    }

    func testMeterCountsFramesAndLatency() throws {
        var m = StreamMeter()
        m.reset(at: 0)
        for i in 0..<120 {
            let t = Double(i) / 60
            m.capture()
            m.frameSent(UInt32(i), submitted: t, bytes: 1000, at: t + 0.005)
            XCTAssertNil(m.report(every: 5, at: t))
            m.acked(upTo: UInt32(i), at: t + 0.020)
        }
        let line = try XCTUnwrap(m.report(every: 2, at: 2))
        XCTAssertTrue(line.contains("fps=60.0") && line.contains("latency p50=20.0") && line.contains("encode p50=5.0"), line)
        XCTAssertNil(m.report(every: 2, at: 5))
    }
}
