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
