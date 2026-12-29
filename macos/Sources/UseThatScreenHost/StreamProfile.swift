import Foundation
import UseThatScreenProtocol

/// Host-side stream settings, kept separately for USB and Wi-Fi.
public struct StreamProfile: Equatable, Sendable {
    public enum RateControl: String, CaseIterable, Sendable {
        /// The app's own rule (`VideoEncoder.useStandardRateControl`).
        case automatic
        /// VideoToolbox's low-latency rate control, with a cap on each second's data.
        case lowLatency
        /// The encoder's normal rate control, without the cap.
        case standard
        /// The encoder's normal rate control, with the cap.
        case standardCapped
    }

    public var rateControl = RateControl.automatic
    /// Highest refresh rate; 0 leaves it to the tablet's request.
    public var maxFps = 0
    /// Frames sent and not yet shown by the tablet (PROTOCOL.md 5.2 allows 3).
    public var framesInFlight = 3
    /// Tells the standard encoder on Apple silicon to expect twice the frame rate, so it does not clock itself down.
    /// Halved the time to encode a frame at 1440x3168 and 60 Hz, 18 to 9 ms on an M3 Max.
    public var doubleRate = true
    /// Replace the client's request, for measuring clients under equal settings; 0 leaves it alone.
    public var testFps = 0
    public var testKbps = 0

    public init() {}

    public static func isUSB(_ link: Link?) -> Bool { link == .loopback || link == .usbAccessory }

    /// At full speed, standard rate control has a slightly lower median latency than low latency at 60 Hz too
    /// (15 against 17 ms on a motorola edge 70 max, with a longer tail: p99 48 against 30 ms), and a
    /// Lenovo TB375FC went from 75 to 95 fps with 5 frames in flight instead of 3.
    public static var usbDefault: StreamProfile {
        var p = StreamProfile()
        p.rateControl = .standard
        p.framesInFlight = 5
        return p
    }

    /// Measured over Wi-Fi (band on the tablet not recorded; see tools/streambench) at 1840x2944 (M3 Max, Lenovo TB375FC): low-latency rate control gave
    /// 23 fps at 120 Hz against 51 without it, and 60 Hz was the most even.
    public static var wifiDefault: StreamProfile {
        var p = StreamProfile()
        p.rateControl = .standardCapped
        p.maxFps = 60
        return p
    }

    /// Reads `<prefix>.rateControl`, `<prefix>.maxFps` and `<prefix>.framesInFlight`.
    /// Anything not set comes from `fallback`.
    public init(defaults: UserDefaults, prefix: String, fallback: StreamProfile = StreamProfile()) {
        self = fallback
        rateControl = defaults.string(forKey: prefix + ".rateControl").flatMap(RateControl.init) ?? fallback.rateControl
        if defaults.object(forKey: prefix + ".maxFps") != nil { maxFps = max(defaults.integer(forKey: prefix + ".maxFps"), 0) }
        testFps = min(max(defaults.integer(forKey: "test.fps"), 0), 120)
        testKbps = min(max(defaults.integer(forKey: "test.kbps"), 0), 200_000)
        doubleRate = defaults.object(forKey: prefix + ".doubleRate") as? Bool ?? fallback.doubleRate
        let n = defaults.integer(forKey: prefix + ".framesInFlight")
        framesInFlight = n == 0 ? fallback.framesInFlight : min(max(n, 1), 8)
    }

    func encoderMode(codec: Codec, width: Int, height: Int, fps: Int, link: Link?) -> (lowLatency: Bool, capped: Bool) {
        switch rateControl {
        case .automatic:
            let standard = VideoEncoder.useStandardRateControl(codec: codec, width: width, height: height, fps: fps, link: link)
            return (!standard, !standard)
        case .lowLatency: return (true, true)
        case .standard: return (false, false)
        case .standardCapped: return (false, true)
        }
    }
}

/// What a stream really did over the last few seconds, for comparing settings.
struct StreamMeter {
    private var sent: [UInt32: (submitted: Double, sent: Double)] = [:]
    private var latencies: [Double] = [], encodes: [Double] = [], sizes: [Int] = [], acks: [Double] = []
    private var captured = 0, started = 0.0

    mutating func reset(at now: Double) { self = StreamMeter(); started = now }
    mutating func capture() { captured += 1 }
    mutating func frameSent(_ id: UInt32, submitted: Double, bytes: Int, at now: Double) {
        sent[id] = (submitted, now)
        encodes.append(now - submitted)
        sizes.append(bytes)
    }
    mutating func acked(upTo id: UInt32, at now: Double) {
        for key in sent.keys where key <= id {
            latencies.append(now - sent.removeValue(forKey: key)!.submitted)
            acks.append(now)
        }
    }

    /// One line per interval, or nil until it has passed. An idle screen reports nothing.
    mutating func report(every interval: Double, at now: Double) -> String? {
        let span = now - started
        guard span >= interval else { return nil }
        defer { let open = sent; reset(at: now); sent = open }
        guard acks.count > 10 else { return nil }
        func q(_ v: [Double], _ p: Double) -> Double { let s = v.sorted(); return s[min(Int(Double(s.count) * p), s.count - 1)] * 1000 }
        let gaps = zip(acks.dropFirst(), acks).map { $0 - $1 }
        return String(format: "METER fps=%.1f captured=%.1f latency p50=%.1f p95=%.1f p99=%.1f encode p50=%.1f p95=%.1f gap p99=%.1f max=%.1f mbps=%.1f maxKB=%d",
                      Double(acks.count) / span, Double(captured) / span, q(latencies, 0.5), q(latencies, 0.95), q(latencies, 0.99),
                      q(encodes, 0.5), q(encodes, 0.95), q(gaps, 0.99), (gaps.max() ?? 0) * 1000,
                      Double(sizes.reduce(0, +)) * 8 / span / 1e6, (sizes.max() ?? 0) / 1024)
    }
}
