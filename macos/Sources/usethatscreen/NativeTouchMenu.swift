#if NATIVE_TOUCH
import AppKit
import NativeTouchSupport

/// Turns native touch on and off for the menu bar app. Only in the experimental build (docs/NATIVE-TOUCH.md).
final class NativeTouchMenu {
    /// Kept across streams, so a rotation or a short reconnect does not ask for permission again.
    let touch = NativeTouch()
    private var release: Timer?
    private var isStreaming = false

    private(set) var enabled: Bool {
        get { NativeTouch.isSupported && UserDefaults.standard.bool(forKey: "nativeTouch") }
        set { UserDefaults.standard.set(newValue, forKey: "nativeTouch") }
    }

    func toggle() {
        enabled.toggle()
        update(isStreaming: isStreaming)
    }

    /// Connects while something streams, and lets go a minute after the last stream, because the
    /// connection keeps the Mac awake. A refused request is not repeated until asked for.
    func update(isStreaming: Bool) {
        self.isStreaming = isStreaming
        if isStreaming || !enabled {
            release?.invalidate()
            release = nil
        }
        if !enabled {
            if touch.state != .off { touch.disconnect() }
        } else if isStreaming {
            if touch.state == .off { touch.connect() }
        } else if touch.state != .off, release == nil {
            release = Timer.scheduledTimer(withTimeInterval: 60, repeats: false) { [weak self] _ in
                self?.release = nil
                self?.touch.disconnect()
            }
        }
    }

    var canAskAgain: Bool {
        if case .failed = touch.state { return enabled && isStreaming }
        return false
    }

    var status: String {
        guard NativeTouch.isSupported else { return "Native touch needs macOS 27.3 or later" }
        switch touch.state {
        case .off: return "Native touch: starts with the stream"
        case .connecting: return "Native touch: allow the request on this Mac"
        case .ready: return "Native touch: on"
        case .failed(let why): return "Native touch: off, \(why)"
        }
    }
}
#endif
