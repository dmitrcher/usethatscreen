import AppKit

/// Tells the user's own mouse or trackpad apart from pointer events this app posts.
final class PointerWatch: @unchecked Sendable {
    static let shared = PointerWatch()

    private let lock = NSLock()
    private var lastMove = 0.0
    private var monitor: Any?
    private var handlers: [ObjectIdentifier: () -> Void] = [:]

    func start() {
        DispatchQueue.main.async {
            guard self.monitor == nil else { return }
            let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
            self.monitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
                guard let self, event.cgEvent?.getIntegerValueField(.eventSourceUnixProcessID) != Int64(getpid()) else { return }
                let call = self.lock.withLock {
                    self.lastMove = CACurrentMediaTime()
                    return Array(self.handlers.values)
                }
                call.forEach { $0() }
            }
        }
    }

    /// Called on the main queue whenever the user moves the pointer.
    func onMove(_ owner: AnyObject, _ handler: (() -> Void)?) {
        lock.withLock { handlers[ObjectIdentifier(owner)] = handler }
    }

    var secondsSinceUserMoved: Double { CACurrentMediaTime() - lock.withLock { lastMove } }
}
