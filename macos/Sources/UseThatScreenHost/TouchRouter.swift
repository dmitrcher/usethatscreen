/// Decides, once per gesture, whether fingers go to macOS as native touches or are turned into
/// mouse events. A gesture never changes path half-way.
struct TouchRouter {
    enum Route: Equatable { case native, simulated, discard }

    private var current: Route?
    /// Whether the last frame routed was the first of a gesture.
    private(set) var startsGesture = false

    /// - Parameters:
    ///   - anyDown: whether this contact frame still has a finger on the screen.
    ///   - canStart: native touch would take a new gesture now.
    ///   - isAlive: native touch can still deliver a gesture already under way.
    mutating func route(anyDown: Bool, canStart: () -> Bool, isAlive: () -> Bool) -> Route {
        startsGesture = current == nil && anyDown
        var route = current ?? (anyDown && canStart() ? .native : .simulated)
        // Lost in the middle of a gesture: ignore the fingers until all of them lift.
        if route == .native, !isAlive() { route = .discard }
        current = anyDown ? route : nil
        return route
    }

    mutating func reset() { current = nil }
}

/// Gives client contact ids (any u8) the small slots macOS follows fingers by.
struct TouchSlots {
    static let count = 5
    private var ids = [UInt8?](repeating: nil, count: count)

    /// The slot for a contact, or nil when every slot is taken.
    mutating func slot(for id: UInt8, lifting: Bool) -> Int? {
        if let i = ids.firstIndex(of: id) {
            if lifting { ids[i] = nil }
            return i
        }
        guard !lifting, let free = ids.firstIndex(of: nil) else { return nil }
        ids[free] = id
        return free
    }

    mutating func reset() { ids = [UInt8?](repeating: nil, count: Self.count) }
}
