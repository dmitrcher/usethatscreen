import CoreMedia
import CoreVideo
import UseThatScreenProtocol
import XCTest
@testable import UseThatScreenHost

final class StreamProfileTests: XCTestCase {
    func testOnlyNegotiated120HzNetworkStreamsGetFiveFrames() {
        XCTAssertEqual(HostSession.frameLimit(link: .network, fps: 120), 5)
        for fps in [60, 90, 119] {
            XCTAssertEqual(HostSession.frameLimit(link: .network, fps: fps), 3)
        }
        for link: Link? in [.loopback, .usbAccessory, nil] {
            XCTAssertEqual(HostSession.frameLimit(link: link, fps: 120), 3)
        }
    }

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
        XCTAssertEqual(StreamProfile(defaults: d, prefix: "usb", fallback: .usbDefault), .usbDefault)
        d.set(0, forKey: "wifi.maxFps")
        XCTAssertEqual(StreamProfile(defaults: d, prefix: "wifi", fallback: .wifiDefault).maxFps, 0)
        d.set("standard", forKey: "wifi.rateControl")
        d.set(60, forKey: "wifi.maxFps")
        d.set("nonsense", forKey: "usb.rateControl")
        let wifi = StreamProfile(defaults: d, prefix: "wifi")
        XCTAssertEqual(wifi.rateControl, .standard)
        XCTAssertEqual(wifi.maxFps, 60)
        XCTAssertEqual(StreamProfile(defaults: d, prefix: "usb"), StreamProfile())
    }

    /// The doubled timeline must stay inside the encoder: the client needs real timestamps, once each and in order.
    func testDoubleRateKeepsRealTimestamps() throws {
        var profile = StreamProfile()
        profile.rateControl = .standardCapped
        profile.doubleRate = true
        let done = expectation(description: "frames")
        done.expectedFulfillmentCount = 10
        let lock = NSLock()
        var got: [Int64] = []
        let enc = try VideoEncoder(codec: .hevc, width: 640, height: 480, fps: 60, bitrateKbps: 4000, link: .network, profile: profile,
                                   onOutput: { out in lock.withLock { got.append(out.pts.value) }; done.fulfill() },
                                   onDrop: { done.fulfill() })
        var buffer: CVPixelBuffer?
        CVPixelBufferCreate(nil, 640, 480, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                            [kCVPixelBufferIOSurfacePropertiesKey: [:]] as CFDictionary, &buffer)
        let sent = (0..<10).map { Int64(5_000_000 + $0 * 16_667) }
        for t in sent { enc.encode(try XCTUnwrap(buffer), pts: CMTime(value: t, timescale: 1_000_000), forceKeyframe: false) }
        wait(for: [done], timeout: 10)
        XCTAssertEqual(got, sent)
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
