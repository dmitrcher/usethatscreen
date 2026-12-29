@_spi(Diagnostics) import AppleScreenSharing
import CoreGraphics
import Foundation
import QuartzCore
import RemoteDesktopCore
import UseThatScreenProtocol

/// Hands fingers to macOS 27.3 and later as real touches. The Mac's own Screen Sharing agent keeps
/// a virtual touch screen for every display; this connects to it over loopback, after the user
/// allows it in the system's dialog. No account name or password is involved.
///
/// The connection outlives a stream, so rotating the tablet does not ask again.
public final class NativeTouch: @unchecked Sendable {
    public enum State: Equatable, Sendable {
        case off, connecting, ready
        case failed(String)
    }

    /// Delivered on the main queue.
    public var onStateChange: ((State) -> Void)?

    private let lock = NSLock()
    private var _state = State.off
    private var session: (any RemoteSession)?
    private var task: Task<Void, Never>?
    private var attempt = 0
    private var settledAt = 0.0
    /// Per display: two devices number their fingers alike, and each display follows its own.
    private var slots: [CGDirectDisplayID: TouchSlots] = [:]

    /// macOS drops touches for 2 s after its own mouse or trackpad moves the pointer. Events posted
    /// by programs, this one included, do not count (measured on 27.3.1).
    private static let pointerQuiet = 2.2

    public init() {}

    public static var isSupported: Bool {
        if #available(macOS 27.3, *) { return true }
        return false
    }

    public var state: State { lock.withLock { _state } }

    // MARK: - Connection

    /// Does nothing unless the state is `off` or `failed`.
    public func connect() {
        let mine: Int? = lock.withLock {
            guard Self.isSupported, _state != .connecting, _state != .ready else { return nil }
            _state = .connecting
            attempt += 1
            return attempt
        }
        guard let mine else { return }
        report(.connecting)
        let t = Task { await self.run(mine) }
        lock.withLock { if attempt == mine { task = t } else { t.cancel() } }
    }

    public func disconnect() {
        let (old, oldTask) = lock.withLock {
            defer { session = nil; task = nil; _state = .off; attempt += 1 }
            return (session, task)
        }
        oldTask?.cancel()
        if let old { Task { await old.disconnect() } }
        report(.off)
    }

    private func run(_ mine: Int) async {
        var backend = AppleScreenSharingBackend()
        backend.loginTypes = [.askToControl]
        backend.receivesPictures = false
        backend.handshakeTimeout = .seconds(90)  // time to answer the system's dialog
        let request = ConnectionRequest(
            options: RemoteDesktopCore.SessionOptions(mode: .require(.standard), wantsAudio: false, wantsClipboard: false,
                                                      clientName: "Use That Screen Touch", requiresEncryption: true),
            transport: Loopback(),
            prompts: StaticPromptHandler(username: "Use That Screen Touch", password: ""))
        let new: any RemoteSession
        do {
            new = try await backend.connect(request)
        } catch {
            finish(mine, .failed(Self.explain(error)))
            return
        }
        guard new.capabilities.touch.isAvailable else {
            await new.disconnect()
            finish(mine, .failed("macOS does not offer touch"))
            return
        }
        let events = new.events()
        let current = lock.withLock {
            guard attempt == mine else { return false }
            session = new
            _state = .ready
            // Input is held for a moment after login; a gesture started then would arrive late.
            settledAt = CACurrentMediaTime() + 3
            return true
        }
        guard current else { await new.disconnect(); return }
        Log.info("native touch connected")
        report(.ready)
        for await event in events {
            switch event {
            case .layoutChanged:
                // The virtual touch screens are made again for the new displays.
                lock.withLock { settledAt = max(settledAt, CACurrentMediaTime() + 1) }
            case .stateChanged(let s) where s.isDisconnected:
                finish(mine, .failed("Screen Sharing ended the connection"))
                return
            default: break
            }
        }
        finish(mine, .failed("Screen Sharing ended the connection"))
    }

    private func finish(_ mine: Int, _ new: State) {
        let current = lock.withLock {
            guard attempt == mine else { return false }
            session = nil
            task = nil
            _state = new
            return true
        }
        guard current else { return }
        Log.info("native touch: \(new)")
        report(new)
    }

    private static func explain(_ error: ConnectionFailure) -> String {
        switch error {
        case .unreachable: return "turn on Screen Sharing in System Settings"
        case .unsupportedServer: return "allow anyone to request control in Screen Sharing settings"
        case .timedOut: return "no answer to the request"
        case .permissionDenied, .authenticationFailed, .cancelled: return "the request was declined"
        default: return "\(error)"
        }
    }

    private func report(_ s: State) {
        DispatchQueue.main.async { self.onStateChange?(s) }
    }

    // MARK: - Touches (called on the input queue)

    func isAlive(on display: CGDirectDisplayID) -> Bool {
        guard let s = lock.withLock({ session }) else { return false }
        return s.capabilities.touch.isAvailable && Self.target(display, in: s.layout) != nil
    }

    func canStart(on display: CGDirectDisplayID) -> Bool {
        guard CACurrentMediaTime() >= lock.withLock({ settledAt }), isAlive(on: display) else { return false }
        return PointerWatch.shared.secondsSinceUserMoved > Self.pointerQuiet
    }

    func send(_ contacts: [TouchContact], to display: CGDirectDisplayID) {
        guard let s = lock.withLock({ session }) else { return }
        let layout = s.layout
        guard let target = Self.target(display, in: layout) else { return }
        let w = Double(target.pixelSize.width - 1), h = Double(target.pixelSize.height - 1)
        let points: [TouchEvent.Contact] = lock.withLock {
            contacts.compactMap { c in
                let lifting = c.action >= 2
                guard let slot = slots[display, default: TouchSlots()].slot(for: c.id, lifting: lifting) else { return nil }
                return TouchEvent.Contact(id: slot, position: PixelPoint(x: Double(c.x) / 65535 * w, y: Double(c.y) / 65535 * h),
                                          phase: c.action == 3 ? .cancelled : lifting ? .lifted : .touching)
            }
        }
        guard !points.isEmpty else { return }
        s.input.send(.touch(TouchEvent(display: target.id, contacts: points, layoutGeneration: layout.generation)))
    }

    /// Forgets the fingers of a gesture that ended without lifting them.
    func resetSlots(on display: CGDirectDisplayID) { lock.withLock { slots[display] = nil } }

    private static func target(_ display: CGDirectDisplayID, in layout: DesktopLayout) -> RemoteDisplay? {
        layout.displays.first { UInt64($0.id.rawValue) == UInt64(display) && $0.state == .live }
    }

    var pointerAges: String {
        String(format: "any pointer event %.2f s ago, user's %.2f s ago", Self.secondsSincePointerMoved(),
               min(PointerWatch.shared.secondsSinceUserMoved, 999))
    }

    static func secondsSincePointerMoved() -> Double {
        [CGEventType.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
            .map { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) }.min() ?? 0
    }
}
