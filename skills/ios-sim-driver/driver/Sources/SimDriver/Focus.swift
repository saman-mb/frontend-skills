import Foundation

public struct FocusGuard {
    public static let stealers: Set<String> = [
        "com.apple.dt.Devices",
        "com.apple.iphonesimulator",
        "com.apple.dt.Xcode",
    ]

    public var lastHuman: String?
    public var current: () -> String?

    public init(lastHuman: String? = nil, current: @escaping () -> String?) {
        self.lastHuman = lastHuman
        self.current = current
    }

    public mutating func note() {
        guard let id = current(), !Self.stealers.contains(id) else { return }
        lastHuman = id
    }

    public func restore(activate: (String) -> Void) {
        guard let lastHuman else { return }
        guard let now = current(), Self.stealers.contains(now), now != lastHuman else { return }
        activate(lastHuman)
    }
}
