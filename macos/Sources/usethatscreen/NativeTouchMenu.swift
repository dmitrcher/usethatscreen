#if NATIVE_TOUCH
import AppKit
import NativeTouchSupport

/// Turns native touch on and off for the menu bar app. Only in the experimental build (docs/NATIVE-TOUCH.md).
final class NativeTouchMenu {
    /// Kept across streams, so a rotation or a short reconnect does not ask for permission again.
    let touch = NativeTouch()
    private var release: Timer?
    private var isStreaming = false

    private(set) var enabled = false

    func toggle() {
        guard NativeTouch.isSupported else { return }
        if !enabled {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "Enable native touch for this launch?"
            alert.informativeText = """
            This app connects only to this Mac. Screen Sharing can also accept requests from other computers on your network. Use a trusted network and approve only the request you initiated.

            Screen Sharing stays on after you quit. Turn it off in System Settings → General → Sharing when finished.
            """
            alert.addButton(withTitle: "Cancel")
            alert.addButton(withTitle: "Enable Native Touch")
            guard alert.runModal() == .alertSecondButtonReturn else { return }
        }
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
                guard let self, self.touch.state == .ready || self.touch.state == .connecting else { return }
                self.touch.disconnect()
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
