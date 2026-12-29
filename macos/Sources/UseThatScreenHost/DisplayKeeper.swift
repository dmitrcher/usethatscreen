import Foundation

/// Holds on to a device's display for a moment after its session ends, so the next session, over the cable or
/// Wi-Fi, takes the same one over and no window has to move.
final class DisplayKeeper<Display>: @unchecked Sendable {
    /// Longer than it takes to find the device again, 1 to 3 s.
    static var hold: Double { 8 }

    private let lock = NSLock()
    private var kept: [Data: (display: Display, token: UUID)] = [:]

    func keep(_ display: Display, for device: Data, seconds: Double = DisplayKeeper.hold) {
        let token = UUID()
        let old = lock.withLock { () -> Display? in
            defer { kept[device] = (display, token) }
            return kept[device]?.display
        }
        _ = old  // released outside the lock
        DispatchQueue.global().asyncAfter(deadline: .now() + seconds) { [weak self] in _ = self?.take(device, token: token) }
    }

    func take(_ device: Data, token: UUID? = nil) -> Display? {
        lock.withLock {
            guard let entry = kept[device], token == nil || token == entry.token else { return nil }
            kept[device] = nil
            return entry.display
        }
    }
}
